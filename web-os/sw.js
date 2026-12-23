// The two headers without which a page has no shared memory, for servers that do not send them,
// such as GitHub Pages; and for the Worker the rule that index.html has. Nothing is kept here
const HEADERS = { 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp',
  'Content-Security-Policy': "default-src 'self'; script-src 'self' 'unsafe-eval'; style-src 'unsafe-inline'; media-src 'self' data:" };
oninstall = () => skipWaiting();
onfetch = e => e.respondWith(fetch(e.request).then(r => {
  if (!r.ok) return r;
  const headers = new Headers(r.headers);
  for (const h in HEADERS) headers.set(h, HEADERS[h]);
  return new Response(r.body, { status: r.status, headers });
}));
