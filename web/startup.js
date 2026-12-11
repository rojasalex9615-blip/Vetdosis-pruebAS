(() => {
  const screen = document.getElementById('vetdosis-startup');
  const status = document.getElementById('startup-status');
  const retry = document.getElementById('startup-retry');
  const bootstrap = document.createElement('script');

  const showRetry = (message) => {
    status.textContent = message;
    retry.hidden = false;
  };

  status.textContent = 'Abriendo VetDosis…';
  retry.addEventListener('click', () => window.location.reload());

  const slowStart = window.setTimeout(() => {
    showRetry('Está tardando más de lo normal. Puedes esperar o reintentar.');
  }, 15000);

  window.addEventListener('flutter-first-frame', () => {
    window.clearTimeout(slowStart);
    screen.remove();
  }, { once: true });

  bootstrap.src = 'flutter_bootstrap.js';
  bootstrap.async = true;
  bootstrap.addEventListener('error', () => {
    window.clearTimeout(slowStart);
    if (screen.isConnected) {
      showRetry('No se pudo abrir VetDosis. Revisa tu conexión e inténtalo otra vez.');
    }
  }, { once: true });
  document.body.append(bootstrap);
})();
