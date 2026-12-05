export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);

  // Serve static CSS/JS/SVG assets from Cloudflare Pages CDN if available,
  // otherwise fall back to proxying them from Railway
  if (url.pathname.startsWith("/assets/")) {
    const staticRes = await context.next();
    if (staticRes.status !== 404) {
      return staticRes;
    }
  }

  const railwayOrigin = (env.RAILWAY_URL || "").replace(/\/+$/, "");
  if (!railwayOrigin) {
    return new Response(
      "Missing RAILWAY_URL environment variable in Cloudflare Pages settings.",
      { status: 500, headers: { "content-type": "text/plain; charset=utf-8" } }
    );
  }

  const targetUrl = new URL(url.pathname + url.search, railwayOrigin);
  const headers = new Headers(request.headers);
  headers.delete("host");
  headers.delete("accept-encoding");
  headers.set("x-forwarded-host", url.host);
  headers.set("x-forwarded-proto", "https");
  headers.set("x-kiri-proxy", "pages");

  const init = {
    method: request.method,
    headers,
    redirect: "manual",
  };

  if (request.method !== "GET" && request.method !== "HEAD") {
    init.body = await request.arrayBuffer();
  }

  const upstream = await fetch(targetUrl.toString(), init);
  const respHeaders = new Headers(upstream.headers);

  // Rewrite any absolute Railway redirect back to the pages.dev origin
  const loc = respHeaders.get("location");
  if (loc && loc.startsWith(railwayOrigin)) {
    respHeaders.set("location", url.origin + loc.slice(railwayOrigin.length));
  }

  return new Response(upstream.body, {
    status: upstream.status,
    statusText: upstream.statusText,
    headers: respHeaders,
  });
}
