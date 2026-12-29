// Lets Rekrab start without internet. Online it always gets the newest files.
const saved = 'rekrab';

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

const isOwn = (url) => new URL(url).origin === self.location.origin;

// Asks the server even when the browser still has a copy.
async function download(url) {
  const answer = await fetch(url, isOwn(url) ? { cache: 'no-cache' } : {});
  if (answer.status === 200) {
    await (await caches.open(saved)).put(url, answer.clone());
  }
  return answer;
}

async function answer(request) {
  const url = request.url.split('#')[0];
  const copy = await caches.match(url);
  // Drawing code and fonts from Google never change under the same address.
  if (copy && !isOwn(url)) return copy;
  try {
    return await part(request, await download(url));
  } catch (e) {
    if (copy) return part(request, copy);
    throw e;
  }
}

// Players ask for sounds in parts, and some insist on getting them that way.
async function part(request, whole) {
  const range = /^bytes=(\d+)-(\d*)$/.exec(request.headers.get('range') || '');
  if (!range || whole.status !== 200) return whole;
  const bytes = await whole.arrayBuffer();
  const from = Number(range[1]);
  const to = Math.min(range[2] ? Number(range[2]) : Infinity, bytes.byteLength - 1);
  return new Response(bytes.slice(from, to + 1), {
    status: 206,
    headers: {
      'Content-Type': whole.headers.get('Content-Type') || '',
      'Content-Range': `bytes ${from}-${to}/${bytes.byteLength}`,
      'Accept-Ranges': 'bytes',
    },
  });
}

self.addEventListener('fetch', (e) => {
  if (e.request.method === 'GET' && e.request.url.startsWith('http')) {
    e.respondWith(answer(e.request));
  }
});

// What the page had loaded before this was running.
self.addEventListener('message', (e) => {
  e.waitUntil(Promise.allSettled(e.data.map(async (url) => {
    if (!(await caches.match(url))) await download(url);
  })));
});
