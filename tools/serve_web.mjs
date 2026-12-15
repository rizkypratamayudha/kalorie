// Serves the production Flutter web build (app/build/web) locally with the
// same COOP/COEP headers as production (needed for Drift's OPFS/SharedArrayBuffer
// path), correct wasm MIME type, and SPA fallback for extensionless paths.
//
// Usage:
//   cd app && flutter build web --release --no-wasm-dry-run
//   node tools/serve_web.mjs [port]
//
// PORT env or the first argument sets the port (default 3000).

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../app/build/web');
const port = Number(process.env.PORT ?? process.argv[2] ?? 3000);
// Bind to localhost by default. Set HOST=0.0.0.0 to expose on the LAN
// (e.g. testing from a phone on the same Wi-Fi).
const host = process.env.HOST ?? '127.0.0.1';

if (!fs.existsSync(path.join(root, 'index.html'))) {
  console.error('app/build/web/index.html not found.');
  console.error('Build first: cd app && flutter build web --release --no-wasm-dry-run');
  process.exit(1);
}

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff2': 'font/woff2',
  '.css': 'text/css; charset=utf-8',
  '.map': 'application/json',
};

const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent((req.url || '/').split('?')[0]);
  const rel = urlPath === '/' ? '/index.html' : urlPath;
  let file = path.normalize(path.join(root, rel));

  if (!file.startsWith(root)) {
    res.writeHead(403);
    res.end('Forbidden');
    return;
  }
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    if (path.extname(rel)) {
      res.writeHead(404);
      res.end('Not found');
      return;
    }
    file = path.join(root, 'index.html');
  }

  const ext = path.extname(file).toLowerCase();
  res.setHeader('Content-Type', TYPES[ext] || 'application/octet-stream');
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
  res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Cache-Control', 'no-cache');
  fs.createReadStream(file).pipe(res);
});

server.listen(port, host, () => {
  console.log(`Kalori web (production build) on http://${host}:${port}`);
  console.log('Stop with Ctrl+C.');
});
