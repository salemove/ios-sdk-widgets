// Tiny mock GliaHub for test/run.sh. Proves the CLI's command logic, timeouts,
// exit codes and failure artifacts; it does NOT prove the live selectors.
//
//   node test/mock-server.mjs <port>
//
//   GET  /            mock hub (302 -> /login while logged out)
//   GET  /login       copy of the real login form structure (verified 2026-12-08)
//   GET  /__state     state the page polls
//   POST /__control   test drives the "visitor"/backend: {loggedIn, available, incoming, visitorSay, visitorEnd, broken, reset}
//   POST /__op        page reports operator actions: {action, text}
//   GET  /__ops       operator actions seen so far (test assertions)
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const port = Number(process.argv[2] || 0);

const initial = () => ({
  loggedIn: true,
  available: false,
  incoming: null, // 'chat' | 'audio' | 'video'
  engagement: null, // { media, messages: [{from, text}], ended }
  broken: false, // render without the availability control and engagement markup
  seq: 0,
});
let state = initial();
let ops = [];

const LOGIN_HTML = `<!DOCTYPE html><html><head><title>Glia</title></head><body>
<form action="/login" method="post">
  <h1>Log in to Glia</h1>
  <label for="email">Email address</label><input id="email" name="email" type="text" placeholder="Enter your email address">
  <label for="password">Password</label><input id="password" name="password" type="password" placeholder="Enter your password">
  <a href="/password/forgot">Forgot password?</a>
  <button id="login-button" type="submit">Log In</button>
</form>
<script>
  // Stands in for the owner completing the login: leave once the server says logged in.
  setInterval(() => fetch('/__state').then((r) => r.json()).then((s) => { if (s.loggedIn) location.href = '/'; }).catch(() => {}), 200);
</script>
</body></html>`;

function body(req) {
  return new Promise((resolve) => {
    let data = '';
    req.on('data', (c) => (data += c));
    req.on('end', () => {
      try {
        resolve(data ? JSON.parse(data) : {});
      } catch {
        resolve({});
      }
    });
  });
}

function send(res, code, type, payload, headers = {}) {
  res.writeHead(code, { 'content-type': type, 'cache-control': 'no-store', ...headers });
  res.end(payload);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  if (req.method === 'GET' && url.pathname === '/') {
    if (!state.loggedIn) return send(res, 302, 'text/plain', '', { location: '/login' });
    return send(res, 200, 'text/html', fs.readFileSync(path.join(HERE, 'mock-hub.html')));
  }
  if (url.pathname === '/login') return send(res, 200, 'text/html', LOGIN_HTML);
  if (url.pathname === '/__state') return send(res, 200, 'application/json', JSON.stringify(state));
  if (url.pathname === '/__ops') return send(res, 200, 'application/json', JSON.stringify(ops));
  if (req.method === 'POST' && url.pathname === '/__control') {
    const c = await body(req);
    if (c.reset) {
      state = initial();
      ops = [];
    }
    if ('loggedIn' in c) state.loggedIn = c.loggedIn;
    if ('available' in c) state.available = c.available;
    if ('broken' in c) state.broken = c.broken;
    if ('incoming' in c) state.incoming = c.incoming;
    if (c.visitorSay && state.engagement) state.engagement.messages.push({ from: 'visitor', text: c.visitorSay });
    if (c.visitorEnd && state.engagement) state.engagement.ended = true;
    state.seq++;
    return send(res, 200, 'application/json', JSON.stringify(state));
  }
  if (req.method === 'POST' && url.pathname === '/__op') {
    const op = await body(req);
    ops.push(op);
    if (op.action === 'accept' && state.incoming) {
      state.engagement = { media: state.incoming, messages: [], ended: false };
      state.incoming = null;
    }
    if (op.action === 'send' && state.engagement) state.engagement.messages.push({ from: 'operator', text: op.text });
    if (op.action === 'end' && state.engagement) state.engagement.ended = true;
    if (op.action === 'available') state.available = !!op.value;
    state.seq++;
    return send(res, 200, 'application/json', JSON.stringify(state));
  }
  send(res, 404, 'text/plain', 'not found');
});

server.listen(port, '127.0.0.1', () => {
  console.log(`MOCK_PORT=${server.address().port}`);
});
