#!/usr/bin/env node
// Operator-side CLI for the glia-mobile-loop harness. See README.md.
//
//   node cli.mjs <command> [args] [--run-dir <dir>] [--timeout <s>] [--media chat|audio|video]
//
// Prints one machine-readable result line (plus artifact paths on failure)
// and exits with a code from lib/errors.mjs.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadConfig, cdpHostPort } from './lib/env.mjs';
import { EXIT, HarnessError, usage } from './lib/errors.mjs';
import { connect, disconnect, hubPage, captureFailure } from './lib/session.mjs';
import { commands } from './lib/commands.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_RUN_DIR = path.resolve(HERE, '..', 'runs', '_adhoc');

// Default --timeout (seconds) per command.
const DEFAULT_TIMEOUT_S = {
  check: 15,
  accept: 60,
  send: 15,
  'expect-message': 30,
  end: 20,
  'expect-engagement-ended': 30,
  'set-available': 15,
  'set-unavailable': 15,
  screenshot: 15,
  inspect: 30,
  'expect-visitor-audio': 30,
};

const USAGE = `usage: operator <command> [args] [--run-dir <dir>] [--timeout <s>]
commands: check | accept [--media chat|audio|video] | send "<text>" | expect-message "<text>" | end
          expect-engagement-ended | set-available | set-unavailable | screenshot <name> | inspect [label]`;

function parseArgs(argv) {
  const positional = [];
  const options = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '-h' || a === '--help') options.help = true;
    else if (a.startsWith('--')) {
      const [key, inline] = a.slice(2).split(/=(.*)/s, 2);
      const value = inline !== undefined ? inline : argv[++i];
      if (value === undefined) throw usage(`--${key} needs a value`);
      options[key] = value;
    } else positional.push(a);
  }
  return { command: positional[0], args: positional.slice(1), options };
}

const quote = (s) => `"${String(s).replace(/["\n\r]/g, ' ')}"`;

function stateFor(status) {
  return (
    { ok: 'ready', unavailable: 'unavailable', not_logged_in: 'not_logged_in', chrome_unreachable: 'chrome_unreachable' }[
      status
    ] || 'unknown'
  );
}

function printResult(command, status, fields) {
  const parts = [];
  if (command === 'check') parts.push(`STATE=${stateFor(status)}`);
  parts.push(`RESULT=${status}`, `CMD=${command || '-'}`);
  for (const [k, v] of Object.entries(fields)) if (v !== undefined) parts.push(`${k.toUpperCase()}=${/\s/.test(String(v)) ? quote(v) : v}`);
  console.log(parts.join(' '));
}

async function main() {
  let parsed;
  try {
    parsed = parseArgs(process.argv.slice(2));
  } catch (e) {
    console.log(`RESULT=usage REASON=${quote(e.message)}`);
    console.error(USAGE);
    return EXIT.USAGE;
  }
  const { command, args, options } = parsed;
  if (options.help || !command) {
    console.error(USAGE);
    return options.help ? EXIT.OK : EXIT.USAGE;
  }
  if (!commands[command]) {
    printResult(command, 'usage', { reason: 'unknown command' });
    console.error(USAGE);
    return EXIT.USAGE;
  }
  const timeoutS = options.timeout !== undefined ? Number(options.timeout) : DEFAULT_TIMEOUT_S[command];
  if (!Number.isFinite(timeoutS) || timeoutS <= 0) {
    printResult(command, 'usage', { reason: '--timeout must be a positive number of seconds' });
    return EXIT.USAGE;
  }

  const config = loadConfig();
  const cdp = cdpHostPort(config.cdpUrl);
  const ctx = {
    hubUrl: config.hubUrl,
    timeoutMs: Math.round(timeoutS * 1000),
    runDir: path.resolve(options['run-dir'] || DEFAULT_RUN_DIR),
    options,
    notes: [],
    note(msg) {
      this.notes.push(msg);
    },
    page: null,
  };

  let browser;
  try {
    browser = await connect(config.cdpUrl);
    ctx.page = await hubPage(browser, ctx.hubUrl, Math.max(ctx.timeoutMs, 30_000), {
      // Off by default: bringing the tab to front also pulls the Chrome window over
      // whatever the owner is working in. Set GLIA_HARNESS_FOCUS_HUB=1 to get it back.
      bringToFront: process.env.GLIA_HARNESS_FOCUS_HUB === '1',
    });
    const fields = await commands[command](ctx, args);
    for (const n of ctx.notes) console.error(`note: ${n}`);
    printResult(command, 'ok', { cdp, ...fields });
    return EXIT.OK;
  } catch (e) {
    for (const n of ctx.notes) console.error(`note: ${n}`);
    const err =
      e instanceof HarnessError
        ? e
        : new HarnessError(EXIT.INTERNAL, 'internal', (e && e.message ? e.message.split('\n')[0] : String(e)), {
            capture: true,
          });
    let reason = err.message;
    if (config.cdpUrl) reason = reason.split(config.cdpUrl).join(`<cdp ${cdp}>`);
    let artifacts = {};
    if (err.capture && ctx.page) artifacts = await captureFailure(ctx.page, ctx.runDir, `${command}-${err.selector || err.status}`);
    printResult(command, err.status, { cdp, selector: err.selector, reason });
    if (artifacts.dom) console.log(`DOM=${artifacts.dom}`);
    if (artifacts.screenshot) console.log(`SCREENSHOT=${artifacts.screenshot}`);
    return err.code;
  } finally {
    await disconnect(browser);
  }
}

process.exitCode = await main();
