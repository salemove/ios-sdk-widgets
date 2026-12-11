// Test helper: changes mock-hub state (acts as visitor/backend), then waits
// until the mock tab has rendered that state, so the next CLI call is deterministic.
// usage: node test/control.mjs <cdp-url> <mock-base-url> '<json>'
//        node test/control.mjs <cdp-url> <mock-base-url> ops   -> prints operator actions JSON
import { chromium } from 'playwright-core';

const [cdp, base, arg] = process.argv.slice(2);
if (arg === 'ops') {
  console.log(JSON.stringify(await (await fetch(`${base}/__ops`)).json()));
  process.exit(0);
}
const res = await fetch(`${base}/__control`, {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: arg,
});
const state = await res.json();

const origin = new URL(base).origin;
const browser = await chromium.connectOverCDP(cdp, { noDefaults: true });
try {
  const page = browser
    .contexts()
    .flatMap((c) => c.pages())
    .find((p) => p.url().startsWith(origin));
  if (page) {
    if (state.loggedIn) {
      await page.waitForURL((u) => u.pathname === '/', { timeout: 10_000 });
      await page.waitForFunction((seq) => (window.__renderedSeq ?? -1) >= seq, state.seq, { timeout: 10_000 });
    } else {
      await page.waitForURL((u) => u.pathname === '/login', { timeout: 10_000 });
    }
  }
} finally {
  await browser.close();
}
