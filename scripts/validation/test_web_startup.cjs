// Run with: node --test scripts/validation/test_web_startup.cjs
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { runInNewContext } = require('node:vm');
const test = require('node:test');

const script = readFileSync(join(__dirname, '../../web/startup.js'), 'utf8');

function launch() {
  const status = { textContent: '' };
  const screen = {
    isConnected: true,
    remove() { this.isConnected = false; },
  };
  const retry = Object.assign(new EventTarget(), { hidden: true });
  const bootstrap = new EventTarget();
  const timers = new Map();
  let reloads = 0;

  const window = Object.assign(new EventTarget(), {
    location: { reload() { reloads++; } },
    setTimeout(callback, ms) { timers.set(ms, callback); return ms; },
    clearTimeout(ms) { timers.delete(ms); },
  });
  const document = {
    getElementById(id) {
      return { 'vetdosis-startup': screen, 'startup-status': status, 'startup-retry': retry }[id];
    },
    createElement(tag) { assert.equal(tag, 'script'); return bootstrap; },
    body: { append(script) { assert.equal(script, bootstrap); } },
  };
  runInNewContext(script, {document, window});
  return { status, screen, retry, bootstrap, timers, window, reloadCount: () => reloads };
}

test('shows loading until Flutter paints; then cancels the fallback', () => {
  const { status, screen, retry, bootstrap, timers, window } = launch();
  assert.match(status.textContent, /Abriendo/);
  assert.equal(retry.hidden, true);
  assert.equal(bootstrap.src, 'flutter_bootstrap.js');
  window.dispatchEvent(new Event('flutter-first-frame'));
  assert.equal(screen.isConnected, false);
  assert.equal(timers.size, 0);
});

test('shows a retry when the bootstrap request fails', () => {
  const { status, retry, bootstrap, timers, reloadCount } = launch();
  bootstrap.dispatchEvent(new Event('error'));
  assert.match(status.textContent, /No se pudo abrir/);
  assert.equal(retry.hidden, false);
  assert.equal(timers.size, 0);
  retry.dispatchEvent(new Event('click'));
  assert.equal(reloadCount(), 1);
});

test('a slow but successful start still removes the loading screen', () => {
  const { status, screen, retry, timers, window } = launch();
  timers.get(15000)();
  assert.match(status.textContent, /Está tardando/);
  assert.equal(retry.hidden, false);
  window.dispatchEvent(new Event('flutter-first-frame'));
  assert.equal(screen.isConnected, false);
});
