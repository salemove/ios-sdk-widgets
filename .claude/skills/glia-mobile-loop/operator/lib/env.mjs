// Reads the two variables the operator CLI needs. Values come from the
// process environment, or from the harness env file (~/.glia-mobile-loop/env,
// overridable with GLIA_HARNESS_ENV_FILE). Only the keys listed in KEYS are
// read from the file; nothing from it is ever printed except the CDP host:port.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export const DEFAULT_HUB_URL = 'https://app.beta.glia.com/';
const KEYS = ['GLIA_HARNESS_CDP_URL', 'GLIA_HARNESS_HUB_URL'];

function envFilePath() {
  return process.env.GLIA_HARNESS_ENV_FILE || path.join(os.homedir(), '.glia-mobile-loop', 'env');
}

function parseEnvFile(file) {
  let text;
  try {
    text = fs.readFileSync(file, 'utf8');
  } catch {
    return {};
  }
  const out = {};
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const m = line.match(/^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/);
    if (!m || !KEYS.includes(m[1])) continue;
    let value = m[2];
    if (/^["']/.test(value)) {
      const q = value[0];
      const end = value.indexOf(q, 1);
      value = end > 0 ? value.slice(1, end) : value.slice(1);
    } else {
      value = value.replace(/\s+#.*$/, '').trim();
    }
    out[m[1]] = value;
  }
  return out;
}

export function loadConfig() {
  const file = parseEnvFile(envFilePath());
  const pick = (k) => (process.env[k] && process.env[k].trim()) || file[k] || '';
  return {
    cdpUrl: pick('GLIA_HARNESS_CDP_URL'),
    hubUrl: pick('GLIA_HARNESS_HUB_URL') || DEFAULT_HUB_URL,
  };
}

// host:port only; never the full URL (it could carry a token).
export function cdpHostPort(cdpUrl) {
  try {
    const u = new URL(cdpUrl);
    return u.host || '?';
  } catch {
    return '?';
  }
}
