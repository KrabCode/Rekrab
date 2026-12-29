{{flutter_js}}
{{flutter_build_config}}

// The app does without its own service worker, since sw.js does more.
_flutter.loader.load();

if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('sw.js');
  window.addEventListener('load', async () => {
    const worker = await navigator.serviceWorker.ready;
    // Time for the fonts and sounds.
    setTimeout(() => worker.active.postMessage([
      location.href.split('#')[0],
      ...performance.getEntriesByType('resource')
          .map((r) => r.name).filter((url) => url.startsWith('http')),
    ]), 5000);
  });
}
