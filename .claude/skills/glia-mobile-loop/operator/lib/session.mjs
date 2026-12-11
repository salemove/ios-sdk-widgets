// Connection to the owner's Chrome and the GliaHub tab.
//
// Rules: attach over CDP, never close the owner's browser, windows, contexts or
// pages. On exit we only disconnect (see disconnect() for the verified
// behaviour of browser.close() on a CDP-attached browser).
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { chromium } from 'playwright-core';
import * as S from '../selectors.mjs';
import { chromeUnreachable, envProblem, notLoggedIn, selectorFailed, isTimeout } from './errors.mjs';

const CONNECT_TIMEOUT_MS = 10_000;

// noDefaults: Playwright leaves the owner's default context as it is. Without
// it, Playwright redirects the profile's downloads into its own temp dir
// (Browser.setDownloadBehavior) and enables focus/media emulation.
// artifactsDir: a private temp dir we delete ourselves (Playwright's own one
// was sometimes left behind after a CDP disconnect).
export async function connect(cdpUrl) {
  if (!cdpUrl) throw envProblem('GLIA_HARNESS_CDP_URL is not set (environment or harness env file)');
  const artifactsDir = fs.mkdtempSync(path.join(os.tmpdir(), 'glia-operator-'));
  try {
    const browser = await chromium.connectOverCDP(cdpUrl, {
      timeout: CONNECT_TIMEOUT_MS,
      noDefaults: true,
      artifactsDir,
    });
    browser.__gliaArtifactsDir = artifactsDir;
    return browser;
  } catch (e) {
    fs.rmSync(artifactsDir, { recursive: true, force: true });
    throw chromeUnreachable(isTimeout(e) ? 'CDP connect timed out' : 'nothing answers CDP at that address');
  }
}

// Playwright 1.65.2, verified by test/run.sh: on a browser obtained with
// connectOverCDP, browser.close() only drops the CDP connection. Chrome keeps
// running and every tab, including tabs this CLI opened, stays open.
export async function disconnect(browser) {
  if (!browser) return;
  try {
    await browser.close();
  } catch {
    // already disconnected
  }
  fs.rmSync(browser.__gliaArtifactsDir, { recursive: true, force: true });
}

// Keeps the hub tab rendering and accepting input while its window is in the
// background, without activating Chrome. Scoped to this CDP session: it ends
// when the CLI disconnects.
async function emulateFocus(page) {
  try {
    const session = await page.context().newCDPSession(page);
    await session.send('Emulation.setFocusEmulationEnabled', { enabled: true });
  } catch {
    // not fatal: commands still work when the tab is visible
  }
}

function sameOrigin(a, b) {
  try {
    return new URL(a).origin === new URL(b).origin;
  } catch {
    return false;
  }
}

// Reuse an existing hub tab (first one found); open one only if none exists.
// A tab we open is left open so the operator stays on the hub.
export async function hubPage(browser, hubUrl, timeoutMs, { bringToFront = false } = {}) {
  const pages = browser.contexts().flatMap((c) => c.pages());
  let page = pages.find((p) => sameOrigin(p.url(), hubUrl));
  if (!page) {
    const context = browser.contexts()[0];
    if (!context) throw envProblem('Chrome has no browser context to open the hub tab in');
    page = await context.newPage();
    try {
      await page.goto(hubUrl, { waitUntil: 'domcontentloaded', timeout: timeoutMs });
    } catch (e) {
      throw envProblem(`hub page did not load (${isTimeout(e) ? 'timeout' : 'navigation error'})`);
    }
  }
  if (bringToFront) await page.bringToFront().catch(() => {});
  else await emulateFocus(page);
  return page;
}

function isLoginUrl(pageUrl, hubUrl) {
  let u;
  try {
    u = new URL(pageUrl);
  } catch {
    return false;
  }
  if (!sameOrigin(pageUrl, hubUrl)) return /^https?:$/.test(u.protocol); // external SSO / IdP page
  return S.LOGIN_PATH_PATTERN.test(u.pathname);
}

// Resolves to 'logged_in' or throws not_logged_in / selector_failed.
export async function ensureLoggedIn(page, hubUrl, timeoutMs) {
  if (isLoginUrl(page.url(), hubUrl)) throw notLoggedIn(`hub tab is on a login page (${safePath(page.url())})`);
  const login = S.loginForm(page);
  const shell = S.appShell(page);
  try {
    await login.or(shell).first().waitFor({ state: 'visible', timeout: timeoutMs });
  } catch (e) {
    if (!isTimeout(e)) throw e;
    if (isLoginUrl(page.url(), hubUrl)) throw notLoggedIn(`hub tab is on a login page (${safePath(page.url())})`);
    throw selectorFailed('appShell', 'neither the login form nor the logged-in app shell is visible');
  }
  if (await login.first().isVisible()) throw notLoggedIn('login form is visible');
  return 'logged_in';
}

// Path only: query strings and fragments can carry tokens or ids.
export function safePath(pageUrl) {
  try {
    const u = new URL(pageUrl);
    return `${u.host}${u.pathname}`;
  } catch {
    return '?';
  }
}

function stamp() {
  return new Date().toISOString().replace(/[:.]/g, '-');
}

export function sanitizeName(name) {
  return String(name).replace(/[^A-Za-z0-9._-]+/g, '_').slice(0, 80) || 'unnamed';
}

export function artifactDir(runDir) {
  const dir = path.join(runDir, 'operator');
  fs.mkdirSync(dir, { recursive: true });
  return dir;
}

// DOM snapshot (main frame + child frames) and full-page screenshot. Both may
// contain operator/visitor data; they stay under runs/ (git-ignored).
export async function captureFailure(page, runDir, label) {
  const dir = artifactDir(runDir);
  const base = path.join(dir, `${sanitizeName(label)}-${stamp()}`);
  const out = {};
  try {
    let html = await page.content();
    for (const frame of page.frames()) {
      if (frame === page.mainFrame()) continue;
      const content = await frame.content().catch(() => null);
      if (content) html += `\n<!-- ===== child frame: ${safePath(frame.url())} ===== -->\n${content}`;
    }
    fs.writeFileSync(`${base}.html`, html);
    out.dom = `${base}.html`;
  } catch {
    // page gone; nothing to save
  }
  try {
    await page.screenshot({ path: `${base}.png`, fullPage: true, timeout: 15_000 });
    out.screenshot = `${base}.png`;
  } catch {
    // ignore
  }
  return out;
}
