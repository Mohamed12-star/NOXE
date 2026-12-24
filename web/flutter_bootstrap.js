{{flutter_js}}
{{flutter_build_config}}

// Pas de service worker Flutter (obsolète : il se désinstalle et recharge la
// page). Le cache est géré par sw.js, enregistré après le démarrage.
// Démarre tout de suite le téléchargement du moteur d'affichage (Safari et
// Firefox utilisent la version complète).
(function () {
  var rev = _flutter.buildConfig && _flutter.buildConfig.engineRevision;
  var chromium = typeof Intl.v8BreakIterator !== 'undefined' && navigator.vendor === 'Google Inc.';
  if (!rev || chromium) return;
  var l = document.createElement('link');
  l.rel = 'preload'; l.as = 'fetch'; l.crossOrigin = 'anonymous';
  l.href = 'https://www.gstatic.com/flutter-canvaskit/' + rev + '/canvaskit.wasm';
  document.head.appendChild(l);
})();

_flutter.loader.load();

if ('serviceWorker' in navigator) {
  window.addEventListener('load', function () {
    navigator.serviceWorker.register('sw.js').catch(function () {});
  });
}
