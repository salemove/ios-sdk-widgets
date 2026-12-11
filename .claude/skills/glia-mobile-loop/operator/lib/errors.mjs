// Exit codes. Keep in sync with README.md.
export const EXIT = {
  OK: 0,
  INTERNAL: 1, // unexpected error (bug in the CLI)
  USAGE: 2, // bad command line
  ASSERTION_FAILED: 3, // the expected thing did not happen within the timeout
  SELECTOR_FAILED: 4, // the UI does not look like selectors.mjs expects
  CHROME_UNREACHABLE: 10, // nothing answering CDP at GLIA_HARNESS_CDP_URL
  NOT_LOGGED_IN: 11, // hub tab shows the login / SSO flow
  OPERATOR_UNAVAILABLE: 12, // logged in, but operator status is unavailable
  ENV_OTHER: 13, // config missing, hub page failed to load, deps not installed
};

export class HarnessError extends Error {
  constructor(code, status, message, extra = {}) {
    super(message);
    this.code = code;
    this.status = status;
    Object.assign(this, extra);
  }
}

export const assertionFailed = (message, extra) =>
  new HarnessError(EXIT.ASSERTION_FAILED, 'assertion_failed', message, { capture: true, ...extra });

export const selectorFailed = (selectorName, message, extra) =>
  new HarnessError(EXIT.SELECTOR_FAILED, 'selector_failed', message, {
    selector: selectorName,
    capture: true,
    ...extra,
  });

export const notLoggedIn = (message = 'hub tab shows the login flow') =>
  new HarnessError(EXIT.NOT_LOGGED_IN, 'not_logged_in', message);

export const chromeUnreachable = (message) =>
  new HarnessError(EXIT.CHROME_UNREACHABLE, 'chrome_unreachable', message);

export const operatorUnavailable = (message = 'operator status is unavailable') =>
  new HarnessError(EXIT.OPERATOR_UNAVAILABLE, 'unavailable', message);

export const envProblem = (message) => new HarnessError(EXIT.ENV_OTHER, 'env_problem', message);

export const usage = (message) => new HarnessError(EXIT.USAGE, 'usage', message);

export const isTimeout = (e) => e && (e.name === 'TimeoutError' || /Timeout \d+ms exceeded/.test(e.message || ''));
