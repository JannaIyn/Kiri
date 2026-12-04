(function () {
  var params = new URLSearchParams(window.location.search);
  var code = params.get('code') || '404';
  var msg  = params.get('message') || '';

  var titles = {
    '400': 'Bad Request',
    '401': 'Unauthorized',
    '403': 'Access Denied',
    '404': 'Page Not Found',
    '405': 'Method Not Allowed',
    '413': 'File Too Large',
    '422': 'Unprocessable Request',
    '429': 'Too Many Requests',
    '500': 'Internal Server Error',
    '503': 'Service Unavailable',
  };
  var descs = {
    '400': 'The request was malformed or missing required fields.',
    '401': 'You need to log in with Discord to access this page.',
    '403': "You don't have permission to access this resource.",
    '404': "The page you're looking for doesn't exist or may have been moved.",
    '405': 'This HTTP method is not allowed on this endpoint.',
    '413': 'The file you uploaded exceeds the maximum allowed size.',
    '422': 'The request could not be processed. Check your input and try again.',
    '429': "You're sending requests too fast. Please slow down and try again.",
    '500': 'Something went wrong on our end. Please try again in a moment.',
    '503': 'The service is temporarily unavailable. Please check back shortly.',
  };

  var title = titles[code] || 'Something Went Wrong';
  var desc  = msg || descs[code] || 'An unexpected error occurred. Please try again or return home.';

  document.getElementById('error-code').textContent  = code;
  document.getElementById('error-title').textContent = title;
  document.getElementById('error-desc').textContent  = desc;
  document.getElementById('page-title').textContent  = code + ' ' + title + ' \u2014 Kiri';

  if (code === '401') {
    var actions = document.querySelector('.error-actions');
    actions.innerHTML =
      '<a href="/auth/login" class="btn-primary">Login with Discord</a>' +
      '<a href="/" class="btn-secondary">Go Home</a>';
  }
})();
