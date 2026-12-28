/* eGRC Platform: never run inside another site's frame (security review 2026-12-28, finding M2).
 * GitHub Pages cannot send a "do not frame" header, and browsers ignore frame-ancestors in a page tag,
 * so the page stops itself. It is the first script on each page: window.stop() ends the page load
 * before any other script is read. Pages on this same address may still frame each other.
 */
(function () {
  'use strict';
  if (window.top === window.self) return;
  try { if (window.top.location.origin === location.origin) return; } catch (e) { /* another site */ }
  window.stop();
  var a = document.createElement('a');
  a.href = location.href; a.target = '_top'; a.rel = 'noopener';
  a.textContent = 'Open this page in its own window';
  var body = document.body || document.documentElement.appendChild(document.createElement('body'));
  body.replaceChildren(a);
  throw new Error('Stopped: this page was opened inside another site.');
})();
