import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { openPilot } from './pilot.mjs';

const assets = new Map([
  ['/', ['index.html', 'text/html; charset=utf-8']],
  ['/fixture-qr.svg', ['fixture-qr.svg', 'image/svg+xml']],
  ['/ui.mjs', ['ui.mjs', 'text/javascript; charset=utf-8']],
]);
const actions = new Map([
  ['/qa/confirm', 'exact'], ['/qa/replay', 'exact'],
  ['/qa/wrong-amount', 'mismatch'], ['/qa/second-transfer', 'second'],
]);

export function makeServer(pilot = openPilot()) {
  const server = createServer(async (req, res) => {
    const origin = `http://127.0.0.1:${server.address().port}`;
    const reply = (code, payload, type = 'application/json; charset=utf-8') => {
      res.writeHead(code, {
        'content-type': type, 'cache-control': 'no-store', 'x-content-type-options': 'nosniff',
        'content-security-policy': "default-src 'none'; script-src 'self'; connect-src 'self'; img-src 'self'; style-src 'unsafe-inline'; frame-ancestors 'none'",
      });
      res.end(type.startsWith('application/json') ? JSON.stringify(payload) : payload);
    };
    // Explicit loopback host blocks alternate origins; POSTs are fixture
    // commands only, not an inbound provider webhook or a generic write API.
    if (req.headers.host !== new URL(origin).host ||
        (req.headers.origin && req.headers.origin !== origin)) {
      return reply(403, { error: 'local_fixture_only' });
    }
    if (req.method === 'GET' && assets.has(req.url)) {
      const [name, type] = assets.get(req.url);
      return reply(200, readFileSync(new URL(name, import.meta.url)), type);
    }
    if (req.method === 'GET' && req.url === '/qa/sale') return reply(200, pilot.snapshot());
    if (req.method !== 'POST' || !['/qa/qr', ...actions.keys()].includes(req.url)) {
      return reply(404, { error: 'unknown_fixture_route' });
    }
    if (req.headers['x-vetdosis-qa'] !== 'fixture' || req.headers['transfer-encoding'] ||
        Number(req.headers['content-length'] ?? 0) !== 0) {
      return reply(403, { error: 'fixture_command_required' });
    }
    try {
      if (req.url === '/qa/qr') return reply(200, await pilot.issueQr());
      const sale = pilot.snapshot();
      if (['/qa/replay', '/qa/second-transfer'].includes(req.url) && !sale.paymentCount) {
        return reply(409, { error: 'confirm_exact_first' });
      }
      return reply(200, await pilot.ingest(...pilot.signedFixture(actions.get(req.url))));
    } catch {
      return reply(409, { error: 'fixture_action_unavailable' });
    }
  });
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const pilot = openPilot();
  const server = makeServer(pilot);
  server.on('close', () => pilot.close());
  server.listen(9108, '127.0.0.1', () => console.log('Caja QA: http://127.0.0.1:9108'));
}
