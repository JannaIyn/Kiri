import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { LuaFactory } from 'wasmoon';

const execFileAsync = promisify(execFile);

const ROOT_DIR = process.cwd();
const OBFUSCATE_LUA_PATH = path.join(ROOT_DIR, 'obfuscate.lua');
const OBFUSCATOR_DIR = path.join(ROOT_DIR, 'obfuscator');
const DARKLUA_BIN = path.join(ROOT_DIR, 'bin', 'darklua');

const DARKLUA_CFG_MAP: Record<string, string> = {
  rename: path.join(ROOT_DIR, 'darklua_rename.json'),
  clean: path.join(ROOT_DIR, 'darklua_clean.json'),
  shrink: path.join(ROOT_DIR, 'darklua_shrink.json'),
  full: path.join(ROOT_DIR, 'darklua_full.json'),
};

export const OBFUSCATE_TIMEOUT_MS = 90_000;
export const DARKLUA_TIMEOUT_MS = 30_000;

interface LuaModuleEntry {
  modName: string;
  chunkName: string;
  source: string;
}

let cachedObfuscateSource: string | null = null;
let cachedModules: LuaModuleEntry[] | null = null;

function loadLuaSources(): { mainSource: string; modules: LuaModuleEntry[] } {
  if (cachedObfuscateSource && cachedModules) {
    return { mainSource: cachedObfuscateSource, modules: cachedModules };
  }

  const mainSource = fs.readFileSync(OBFUSCATE_LUA_PATH, 'utf-8');
  const modules: LuaModuleEntry[] = [];

  function walk(dir: string, prefixParts: string[]) {
    const entries = fs.readdirSync(dir, { withFileTypes: true });
    for (const entry of entries) {
      const fullPath = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(fullPath, [...prefixParts, entry.name]);
      } else if (entry.isFile() && entry.name.endsWith('.lua')) {
        const base = entry.name.slice(0, -4);
        const modParts = base === 'init' ? prefixParts : [...prefixParts, base];
        const modName = modParts.join('.');
        const relPath = path.relative(ROOT_DIR, fullPath).replace(/\\/g, '/');
        modules.push({
          modName,
          chunkName: `@./${relPath}`,
          source: fs.readFileSync(fullPath, 'utf-8'),
        });
      }
    }
  }

  walk(OBFUSCATOR_DIR, ['obfuscator']);

  cachedObfuscateSource = mainSource;
  cachedModules = modules;
  return { mainSource, modules };
}

export interface ObfuscateResult {
  ok: boolean;
  output?: string;
  info: string;
}

export async function obfuscateSource(
  sourceCode: string,
  levelNum: number,
  disabledLayers = ''
): Promise<ObfuscateResult> {
  if (!sourceCode || sourceCode.length === 0) {
    return { ok: false, info: 'Exit `1`\n```\nEmpty script\n```' };
  }

  const { mainSource, modules } = loadLuaSources();
  const factory = new LuaFactory();
  const lua = await factory.createEngine({ injectObjects: false });

  let timeoutHandle: NodeJS.Timeout | null = null;

  try {
    const runPromise = (async () => {
      lua.global.set('__KIRI_INPUT__', sourceCode);
      lua.global.set('__KIRI_LEVEL__', String(levelNum));
      lua.global.set('__KIRI_DISABLED__', disabledLayers || '');

      // Seed math.random with Node high-res entropy before obfuscate.lua runs
      const seed = Math.floor(Date.now() % 2147483647) ^ Math.floor(Math.random() * 1e9);
      lua.global.set('__KIRI_SEED__', seed);

      // Register all obfuscator.* modules in package.preload
      for (const mod of modules) {
        lua.global.set('__KIRI_MOD_NAME__', mod.modName);
        lua.global.set('__KIRI_MOD_CHUNK__', mod.chunkName);
        lua.global.set('__KIRI_MOD_SRC__', mod.source);
        await lua.doString(`
          local fn, err = load(__KIRI_MOD_SRC__, __KIRI_MOD_CHUNK__)
          if not fn then error(err) end
          package.preload[__KIRI_MOD_NAME__] = fn
        `);
      }

      lua.global.set('__KIRI_MAIN_SRC__', mainSource);

      const output = await lua.doString(`
        arg = { "input.lua", __KIRI_LEVEL__, __KIRI_DISABLED__ }
        local __out = {}
        local __orig_open = io.open
        io.open = function(p, mode)
          if p == "input.lua" then
            return {
              read = function() return __KIRI_INPUT__ end,
              close = function() end,
            }
          end
          return __orig_open(p, mode)
        end
        io.write = function(...)
          for i = 1, select('#', ...) do
            __out[#__out + 1] = tostring(select(i, ...))
          end
        end
        io.stdout = {
          flush = function() end,
          write = function(_, ...) io.write(...) end,
        }
        math.randomseed(__KIRI_SEED__)

        local fn, err = load(__KIRI_MAIN_SRC__, "@obfuscate.lua")
        if not fn then error(err) end
        fn()
        return table.concat(__out)
      `);

      const outStr = typeof output === 'string' ? output : String(output ?? '');
      if (!outStr || outStr.length === 0) {
        return { ok: false, info: 'Empty output.\n```\n(no output)\n```' };
      }
      return { ok: true, output: outStr, info: 'ok' };
    })();

    const timeoutPromise = new Promise<ObfuscateResult>((resolve) => {
      timeoutHandle = setTimeout(() => {
        resolve({ ok: false, info: `Timed out after ${OBFUSCATE_TIMEOUT_MS / 1000}s.` });
      }, OBFUSCATE_TIMEOUT_MS);
    });

    return await Promise.race([runPromise, timeoutPromise]);
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    return {
      ok: false,
      info: `Exit \`1\`\n\`\`\`\n${msg || '(no output)'}\n\`\`\``,
    };
  } finally {
    if (timeoutHandle) clearTimeout(timeoutHandle);
    try {
      lua.global.close();
    } catch {
      // ignore cleanup errors
    }
  }
}

export async function runDarklua(
  sourceCode: string,
  mode = 'minify'
): Promise<ObfuscateResult> {
  // Ensure darklua binary is executable
  try {
    fs.chmodSync(DARKLUA_BIN, 0o755);
  } catch {
    // ignore if chmod fails
  }

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'kiri-dl-'));
  const inPath = path.join(tmpDir, 'input.lua');
  const outPath = path.join(tmpDir, 'output.lua');

  try {
    fs.writeFileSync(inPath, sourceCode, 'utf-8');
    const cfg = DARKLUA_CFG_MAP[mode];
    const args = cfg
      ? ['process', '--config', cfg, inPath, outPath]
      : ['minify', inPath, outPath];

    await execFileAsync(DARKLUA_BIN, args, {
      timeout: DARKLUA_TIMEOUT_MS,
      maxBuffer: 16 * 1024 * 1024,
      env: { PATH: '/usr/bin:/bin:/usr/local/bin', HOME: '/tmp' },
    });

    if (!fs.existsSync(outPath)) {
      return { ok: false, info: 'Darklua produced no output.' };
    }
    const output = fs.readFileSync(outPath, 'utf-8');
    if (!output || output.length === 0) {
      return { ok: false, info: 'Darklua produced an empty output.' };
    }
    return { ok: true, output, info: 'ok' };
  } catch (err: unknown) {
    const e = err as { killed?: boolean; stderr?: string; stdout?: string; message?: string };
    if (e.killed) {
      return { ok: false, info: `Darklua timed out after ${DARKLUA_TIMEOUT_MS / 1000}s.` };
    }
    const detail = (e.stderr || e.stdout || e.message || '(no output)').trim();
    return { ok: false, info: detail };
  } finally {
    try {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    } catch {
      // ignore cleanup errors
    }
  }
}
