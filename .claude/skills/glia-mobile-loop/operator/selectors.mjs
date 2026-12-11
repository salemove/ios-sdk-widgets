// Every GliaHub selector used by the operator CLI lives in this file.
//
// Each entry says what it targets and whether it was VERIFIED against the live
// GliaHub page (with the date and URL) or is an UNVERIFIED best guess. To repair
// or calibrate selectors, run `node cli.mjs inspect` with the owner logged in
// and follow "Selector calibration" in README.md. The mock page in
// test/mock-hub.html mirrors these guesses; update it together with this file.
//
// Prefer role / accessible-name / test-id locators over CSS structure.

// ---------------------------------------------------------------------------
// Login detection
// ---------------------------------------------------------------------------

// Paths on the hub origin that belong to the login flow.
// VERIFIED 2026-12-08: https://app.beta.glia.com/ redirects to /login when
// logged out; "Additional Options" leads to /account (account-name step);
// "Forgot password?" links to /password/forgot; "Forgot account name?" links
// to /reminders/account_assignments.
// UNVERIFIED: /sso, /saml, /users/sign_in, /logout (included defensively).
export const LOGIN_PATH_PATTERN =
  /^\/(login|account|password|reminders|sso|saml|users\/sign_in|logout)(\/|$)/i;

// The hub login form (email/password page and account-name page).
// VERIFIED 2026-12-08 on https://app.beta.glia.com/login and /account:
// both pages have <button id="login-button" type="submit"> ("Log In" / "Next");
// /login has <input id="password" type="password">.
export const loginForm = (page) =>
  page.locator('#login-button').or(page.locator('input[type="password"]:visible'));

// ---------------------------------------------------------------------------
// Logged-in application shell
// ---------------------------------------------------------------------------

// Something that exists on every logged-in GliaHub screen and never on the
// login page. UNVERIFIED: the login page has no navigation landmark (VERIFIED
// 2026-12-08), so any navigation landmark is used as the logged-in marker.
export const appShell = (page) => page.getByRole('navigation').first();

// ---------------------------------------------------------------------------
// Operator availability
// ---------------------------------------------------------------------------

// The control that shows/toggles operator availability.
// UNVERIFIED. Guess: a switch/checkbox whose accessible name contains
// "availab", or a button labelled "Available" / "Unavailable".
const AVAILABILITY_NAME = /availab/i;
const AVAILABLE_LABEL = /\bavailable\b/i; // does not match "Unavailable"
const UNAVAILABLE_LABEL = /\bunavailable\b/i;

export const availabilityControl = (page) =>
  page
    .getByRole('switch', { name: AVAILABILITY_NAME })
    .or(page.getByRole('checkbox', { name: AVAILABILITY_NAME }))
    .or(page.getByRole('button', { name: AVAILABLE_LABEL }))
    .or(page.getByRole('button', { name: UNAVAILABLE_LABEL }))
    .first();

// Visible only while the operator is in the given state ('available' | 'unavailable').
// VERIFIED 2026-12-10 for 'available' on app.beta.glia.com: the header holds
// `.availability-radio-buttons` with `.radiobutton-video|voice|text`, each
// carrying `.active` while the operator takes that media. 'unavailable' (none
// of the three active) is derived from the same markup, not yet seen live.
// The role-based alternatives are the original guesses, kept for the mock.
const ANY_MEDIA_ACTIVE =
  '.radiobutton-video.active, .radiobutton-voice.active, .radiobutton-text.active';
export const availabilityIs = (page, state) => {
  const checked = state === 'available';
  const label = checked ? AVAILABLE_LABEL : UNAVAILABLE_LABEL;
  const hub = checked
    ? `.availability-radio-buttons:has(${ANY_MEDIA_ACTIVE})`
    : `.availability-radio-buttons:not(:has(${ANY_MEDIA_ACTIVE}))`;
  return page
    .locator(hub)
    .or(page
    .getByRole('switch', { name: AVAILABILITY_NAME, checked })
    .or(page.getByRole('checkbox', { name: AVAILABILITY_NAME, checked }))
    .or(page.getByRole('button', { name: label })))
    .first();
};

// Option in an availability dropdown/menu, if clicking the control opens one
// instead of toggling directly. UNVERIFIED.
export const availabilityOption = (page, state) => {
  const name = state === 'available' ? /^\s*available\s*$/i : /^\s*unavailable\b/i;
  return page
    .getByRole('menuitem', { name })
    .or(page.getByRole('menuitemradio', { name }))
    .or(page.getByRole('option', { name }))
    .first();
};

// ---------------------------------------------------------------------------
// Incoming engagement request
// ---------------------------------------------------------------------------

// The accept button of an incoming engagement request.
// VERIFIED 2026-12-10: `.incoming-call-buttons .accept-incoming-call` inside `.visitor-calling`
// (header text "Incoming Chat Engagement"). The role-based guess is kept for the mock.
export const acceptButton = (page) =>
  page
    .locator('.incoming-call-buttons .accept-incoming-call')
    .or(page.getByRole('button', { name: /^\s*accept\b/i }))
    .first();

// The container of an incoming request (used only to check its media type
// with `accept --media`). VERIFIED 2026-12-10: `.visitor-calling`, whose accept control is a
// `span.accept-incoming-call` with no accessible name (found on a video request). The
// dialog/alert alternatives are the original guesses, kept for the mock.
export const incomingRequest = (page) =>
  page
    .locator('.visitor-calling')
    .or(page.getByRole('alertdialog'))
    .or(page.getByRole('dialog'))
    .or(page.getByRole('alert'))
    .filter({
      has: page
        .locator('.accept-incoming-call')
        .or(page.getByRole('button', { name: /^\s*accept\b/i })),
    })
    .first();

// Text of a request for a given media type. UNVERIFIED.
export const MEDIA_TEXT = {
  chat: /\b(chat|text|message)\b/i,
  audio: /\b(audio|voice|phone)\b/i,
  video: /\bvideo\b/i,
};

// ---------------------------------------------------------------------------
// Active engagement
// ---------------------------------------------------------------------------

// Chat message composer of the active engagement. VERIFIED 2026-12-10:
// textarea with placeholder "Enter message"; there is no Send button, Enter sends.
export const chatComposer = (page) =>
  page
    .getByRole('textbox', { name: /message/i })
    .or(page.getByPlaceholder(/message/i))
    .first();

// Send button next to the composer. UNVERIFIED. If not visible, the CLI
// presses Enter in the composer instead.
export const sendButton = (page) => page.getByRole('button', { name: /^\s*send\b/i }).first();

// Chat transcript container.
// VERIFIED 2026-12-10: `.chat-history` (bubbles are `.gl-chat-msg-bubble`,
// operator ones carry `-outbound`). Role/test-id alternatives kept for the mock.
export const transcript = (page) =>
  page
    .locator('.chat-history')
    .or(page.getByRole('log'))
    .or(page.getByTestId(/transcript|messages|chat-log/i))
    .first();

// Call controls shown when an audio/video engagement is connected. UNVERIFIED.
export const callControls = (page) =>
  page.getByRole('button', { name: /\b(mute|unmute|camera|hang ?up|end call)\b/i }).first();

// Button that ends the active engagement.
// VERIFIED 2026-12-10: `a.visitor-end-button[aria-label="End Engagement"]`.
export const endEngagementButton = (page) =>
  page
    .locator('a.visitor-end-button')
    .or(page.getByRole('button', { name: /^\s*end( (engagement|chat|call|session))?\s*$/i }))
    .first();

// Confirmation button in the "end engagement?" dialog, if one is shown. UNVERIFIED.
export const endConfirmButton = (page) =>
  page
    .getByRole('dialog')
    .or(page.getByRole('alertdialog'))
    .getByRole('button', { name: /^\s*(end|end engagement|yes|confirm)\s*$/i })
    .first();

// Text shown once an engagement has ended (by either side). UNVERIFIED.
export const engagementEndedMarker = (page) =>
  page.getByText(/\b(engagement|chat|call) (has )?ended\b|\bvisitor (has )?(left|ended)\b/i).first();
