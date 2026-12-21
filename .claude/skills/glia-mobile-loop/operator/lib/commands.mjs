// Operator commands. Each returns an object of key/value pairs for the result
// line, or throws a HarnessError. No fixed sleeps: every wait is a Playwright
// auto-wait with an explicit timeout.
import fs from 'node:fs';
import path from 'node:path';
import * as S from '../selectors.mjs';
import { ensureLoggedIn, artifactDir, sanitizeName, safePath } from './session.mjs';
import { assertionFailed, selectorFailed, operatorUnavailable, usage, isTimeout } from './errors.mjs';

// Shorter wait for structural elements that must already be on screen.
const structureTimeout = (ctx) => Math.min(ctx.timeoutMs, 10_000);

async function visibleOrSelectorFailure(locator, name, timeoutMs, what) {
  try {
    await locator.waitFor({ state: 'visible', timeout: timeoutMs });
  } catch (e) {
    if (!isTimeout(e)) throw e;
    throw selectorFailed(name, `${what} not found`);
  }
}

// 'available' | 'unavailable'; throws selector_failed if the control is not found.
async function readAvailability(page, timeoutMs) {
  const available = S.availabilityIs(page, 'available');
  const unavailable = S.availabilityIs(page, 'unavailable');
  await visibleOrSelectorFailure(available.or(unavailable).first(), 'availabilityIs', timeoutMs, 'availability control');
  const a = await available.isVisible();
  const u = await unavailable.isVisible();
  if (a === u) throw selectorFailed('availabilityIs', 'availability state is ambiguous (both or neither state matched)');
  return a ? 'available' : 'unavailable';
}

// Fails fast when the operator is definitely unavailable. If the availability
// control cannot be found, the command continues (with a note) so a broken
// availability selector does not block accept/send/end.
async function guardAvailable(ctx) {
  try {
    if ((await readAvailability(ctx.page, structureTimeout(ctx))) === 'unavailable') throw operatorUnavailable();
  } catch (e) {
    if (e.status === 'selector_failed') ctx.note('availability not readable (selector availabilityIs); continuing');
    else throw e;
  }
}

async function waitEnded(page, timeoutMs) {
  const composer = S.chatComposer(page);
  const marker = S.engagementEndedMarker(page);
  try {
    await Promise.any([
      composer.waitFor({ state: 'hidden', timeout: timeoutMs }),
      marker.waitFor({ state: 'visible', timeout: timeoutMs }),
    ]);
  } catch {
    throw assertionFailed(`engagement did not end within ${timeoutMs / 1000}s (composer still shown, no ended text)`);
  }
}

// Audio the operator's browser receives from the visitor. The RTCPeerConnections of the hub page
// are found through the debugger (Runtime.queryObjects); the page's own code is not touched.
async function onPeerConnections(page, functionDeclaration, args = []) {
  const session = await page.context().newCDPSession(page);
  try {
    const proto = await session.send('Runtime.evaluate', { expression: 'RTCPeerConnection.prototype' });
    const found = await session.send('Runtime.queryObjects', { prototypeObjectId: proto.result.objectId });
    const result = await session.send('Runtime.callFunctionOn', {
      objectId: found.objects.objectId,
      functionDeclaration,
      arguments: args.map((value) => ({ value })),
      awaitPromise: true,
      returnByValue: true,
    });
    return JSON.parse(result.result.value);
  } finally {
    await session.detach().catch(() => {});
  }
}

// Packets received on the busiest inbound audio stream, or null when there is none.
const INBOUND_PACKETS = `async function() {
  let best = null;
  for (const pc of this) {
    if (pc.connectionState === 'closed') continue;
    (await pc.getStats()).forEach((s) => {
      if (s.kind === 'audio' && s.type === 'inbound-rtp' && (best === null || s.packetsReceived > best)) best = s.packetsReceived;
    });
  }
  return JSON.stringify(best);
}`;

// Listens to the visitor's audio for `ms` and counts the moments when a single pitch near `hz`
// stands out of the speech band. Loudness alone would also rise with talk or noise in the room.
const HEAR_PITCH = `async function(ms, hz) {
  const tracks = [];
  for (const pc of this) {
    if (pc.connectionState === 'closed') continue;
    for (const r of pc.getReceivers()) if (r.track && r.track.kind === 'audio' && r.track.readyState === 'live') tracks.push(r.track);
  }
  if (!tracks.length) return JSON.stringify(null);
  const audio = new AudioContext();
  try {
    await audio.resume();
    const analyser = audio.createAnalyser();
    analyser.fftSize = 4096;
    analyser.smoothingTimeConstant = 0;
    for (const t of tracks) audio.createMediaStreamSource(new MediaStream([t])).connect(analyser);
    const bins = new Float32Array(analyser.frequencyBinCount);
    const width = audio.sampleRate / analyser.fftSize;
    const from = Math.floor(300 / width), to = Math.ceil(3400 / width);
    let samples = 0, hits = 0, best = 0;
    const started = performance.now();
    while (performance.now() - started < ms) {
      await new Promise((r) => setTimeout(r, 100));
      analyser.getFloatFrequencyData(bins);
      let peak = from;
      for (let i = from; i <= to; i++) if (bins[i] > bins[peak]) peak = i;
      const band = Array.from(bins.slice(from, to + 1)).sort((a, b) => a - b);
      const above = bins[peak] - band[Math.floor(band.length / 2)];
      samples++;
      if (Math.abs(peak * width - hz) <= 60 && above >= 25 && bins[peak] > -80) { hits++; best = Math.max(best, above); }
    }
    return JSON.stringify({ samples, hits, best: Math.round(best), state: audio.state });
  } finally {
    await audio.close();
  }
}`;

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const TONE_HZ = 1000;

export const commands = {
  // Proves sound travels visitor -> operator. Waits for the visitor's audio stream, listens to it
  // for 1.5 s as it is, then plays --tone <file> (a 1 kHz tone) on the Mac's speakers, which the
  // simulator hears through the Mac's microphone, and listens for 2 s more. Passes when the tone's
  // pitch is heard while it plays and was not there before. Unmutes the Mac for the tone and
  // restores the mute after.
  async 'expect-visitor-audio'(ctx) {
    const tone = ctx.options.tone;
    if (!tone || !fs.existsSync(tone)) throw usage('expect-visitor-audio needs --tone <sound file>');
    const deadline = Date.now() + ctx.timeoutMs;
    let packets = null;
    while (Date.now() < deadline) {
      packets = await onPeerConnections(ctx.page, INBOUND_PACKETS);
      if (packets > 20) break;
      await pause(500);
    }
    if (!(packets > 20)) throw assertionFailed(`no audio stream from the visitor within ${ctx.timeoutMs / 1000}s`);
    const { execFileSync, spawn } = await import('node:child_process');
    const osa = (script) => execFileSync('osascript', ['-e', script], { encoding: 'utf8' }).trim();
    const before = await onPeerConnections(ctx.page, HEAR_PITCH, [1500, TONE_HZ]);
    const wasMuted = osa('output muted of (get volume settings)') === 'true';
    let during;
    try {
      if (wasMuted) osa('set volume without output muted');
      const player = spawn('afplay', [tone], { stdio: 'ignore' });
      during = await onPeerConnections(ctx.page, HEAR_PITCH, [2000, TONE_HZ]);
      player.kill();
    } finally {
      if (wasMuted) osa('set volume with output muted');
    }
    const after = await onPeerConnections(ctx.page, INBOUND_PACKETS);
    if (!before || !during || after === null) throw assertionFailed('the audio stream from the visitor disappeared during the measurement');
    const fields = {
      packets: after - packets,
      heard_before: `${before.hits}/${before.samples}`,
      heard_with_tone: `${during.hits}/${during.samples}`,
      tone_above_band_db: during.best,
    };
    const numbers = `heard in ${fields.heard_with_tone} moments with the tone, ${fields.heard_before} before it`;
    if (after <= packets) throw assertionFailed('the visitor audio stream stopped: no new packets during the measurement');
    if (before.hits * 5 > before.samples) throw assertionFailed(`a ${TONE_HZ} Hz sound was already there before the tone, so the check cannot tell: ${numbers}`);
    if (during.hits * 2 < during.samples) throw assertionFailed(`the tone did not reach the operator: ${numbers}`);
    return fields;
  },

  async check(ctx) {
    await ensureLoggedIn(ctx.page, ctx.hubUrl, ctx.timeoutMs);
    const state = await readAvailability(ctx.page, structureTimeout(ctx));
    if (state === 'unavailable') throw operatorUnavailable();
    return {};
  },

  async accept(ctx) {
    const media = ctx.options.media;
    if (media && !S.MEDIA_TEXT[media]) throw usage('--media must be chat, audio or video');
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    const accept = S.acceptButton(ctx.page);
    // Live GliaHub shows the operator as unavailable while a request is ringing.
    if (!(await accept.isVisible())) await guardAvailable(ctx);
    try {
      await accept.waitFor({ state: 'visible', timeout: ctx.timeoutMs });
    } catch (e) {
      if (!isTimeout(e)) throw e;
      throw assertionFailed(
        `no incoming engagement request within ${ctx.timeoutMs / 1000}s ` +
          '(if the hub did show one, selector acceptButton is wrong: see artifacts)'
      );
    }
    if (media) {
      // UNVERIFIED: the request container and its media wording are guesses.
      const req = S.incomingRequest(ctx.page);
      if (!(await req.isVisible())) throw selectorFailed('incomingRequest', 'incoming request container not found');
      const text = (await req.innerText()).slice(0, 2000);
      if (!S.MEDIA_TEXT[media].test(text)) throw assertionFailed(`incoming request does not look like a ${media} request`);
    }
    await accept.click({ timeout: structureTimeout(ctx) });
    const active =
      media === 'audio' || media === 'video'
        ? S.callControls(ctx.page).or(S.chatComposer(ctx.page)).first()
        : S.chatComposer(ctx.page);
    await visibleOrSelectorFailure(
      active,
      media === 'audio' || media === 'video' ? 'callControls|chatComposer' : 'chatComposer',
      Math.max(structureTimeout(ctx), 20_000),
      'engagement view after accept'
    );
    return media ? { media } : {};
  },

  async send(ctx, [text]) {
    if (!text) throw usage('send needs the message text');
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    const composer = S.chatComposer(ctx.page);
    await visibleOrSelectorFailure(composer, 'chatComposer', structureTimeout(ctx), 'chat composer (is an engagement active?)');
    await composer.fill(text, { timeout: structureTimeout(ctx) });
    const send = S.sendButton(ctx.page);
    if (await send.isVisible()) await send.click({ timeout: structureTimeout(ctx) });
    else await composer.press('Enter');
    const log = S.transcript(ctx.page);
    await visibleOrSelectorFailure(log, 'transcript', structureTimeout(ctx), 'chat transcript');
    try {
      await log.getByText(text, { exact: false }).first().waitFor({ state: 'visible', timeout: ctx.timeoutMs });
    } catch (e) {
      if (!isTimeout(e)) throw e;
      throw assertionFailed(`sent message not shown in the transcript within ${ctx.timeoutMs / 1000}s`);
    }
    return {};
  },

  async 'expect-message'(ctx, [text]) {
    if (!text) throw usage('expect-message needs the expected text');
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    const log = S.transcript(ctx.page);
    await visibleOrSelectorFailure(log, 'transcript', structureTimeout(ctx), 'chat transcript (is an engagement active?)');
    try {
      await log.getByText(text, { exact: false }).first().waitFor({ state: 'visible', timeout: ctx.timeoutMs });
    } catch (e) {
      if (!isTimeout(e)) throw e;
      throw assertionFailed(`message not seen in the transcript within ${ctx.timeoutMs / 1000}s`);
    }
    return {};
  },

  async end(ctx) {
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    const endButton = S.endEngagementButton(ctx.page);
    await visibleOrSelectorFailure(endButton, 'endEngagementButton', structureTimeout(ctx), 'end engagement button');
    await endButton.click({ timeout: structureTimeout(ctx) });
    const confirm = S.endConfirmButton(ctx.page);
    const first = await Promise.any([
      confirm.waitFor({ state: 'visible', timeout: structureTimeout(ctx) }).then(() => 'confirm'),
      waitEnded(ctx.page, ctx.timeoutMs).then(() => 'ended'),
    ]).catch(() => 'neither');
    if (first === 'confirm') {
      // Live GliaHub (2026-12-10): the dialog can close by itself before the click lands;
      // whether the engagement ended is decided by waitEnded, not by this click.
      await confirm.click({ timeout: structureTimeout(ctx) }).catch((e) => {
        if (!isTimeout(e)) throw e;
      });
      await waitEnded(ctx.page, ctx.timeoutMs);
    } else if (first === 'neither') {
      throw assertionFailed(`engagement did not end within ${ctx.timeoutMs / 1000}s after clicking end`);
    }
    return {};
  },

  // Reloads the hub tab during an active engagement: the operator disconnects and reconnects
  // (the trigger of MOB-5720). Passes when the engagement view is back.
  async reconnect(ctx) {
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    const endButton = S.endEngagementButton(ctx.page);
    await visibleOrSelectorFailure(endButton, 'endEngagementButton', structureTimeout(ctx), 'end engagement button (is an engagement active?)');
    await ctx.page.reload({ waitUntil: 'domcontentloaded', timeout: ctx.timeoutMs });
    await ensureLoggedIn(ctx.page, ctx.hubUrl, ctx.timeoutMs);
    try {
      await endButton.waitFor({ state: 'visible', timeout: ctx.timeoutMs });
    } catch (e) {
      if (!isTimeout(e)) throw e;
      throw assertionFailed(`engagement view did not come back within ${ctx.timeoutMs / 1000}s after reloading the hub`);
    }
    return {};
  },

  // UNVERIFIED (phase 5/7): visitor ended the engagement; operator side shows it.
  async 'expect-engagement-ended'(ctx) {
    await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
    await waitEnded(ctx.page, ctx.timeoutMs);
    return {};
  },

  // UNVERIFIED: changes operator state. Only for explicit recovery; `check` never calls it.
  async 'set-available'(ctx) {
    return setAvailability(ctx, 'available');
  },
  async 'set-unavailable'(ctx) {
    return setAvailability(ctx, 'unavailable');
  },

  async screenshot(ctx, [name]) {
    if (!name) throw usage('screenshot needs a name');
    const file = path.join(artifactDir(ctx.runDir), `${sanitizeName(name)}.png`);
    await ctx.page.screenshot({ path: file, fullPage: true, timeout: ctx.timeoutMs });
    return { file };
  },

  // Selector calibration dump. See README "Selector calibration".
  async inspect(ctx, [label]) {
    const page = ctx.page;
    const dir = artifactDir(ctx.runDir);
    const tag = label ? `${sanitizeName(label)}-` : '';
    const base = path.join(dir, `inspect-${tag}${new Date().toISOString().replace(/[:.]/g, '-')}`);
    // Give a freshly opened tab a moment to render without sleeping blindly.
    await page.waitForLoadState('networkidle', { timeout: Math.min(ctx.timeoutMs, 15_000) }).catch(() => {});
    const frames = [];
    for (const frame of page.frames()) {
      const aria = await frame.locator('body').ariaSnapshot({ timeout: 5_000 }).catch((e) => `ERROR: ${e.message.split('\n')[0]}`);
      const elements = await frame.evaluate(collectElements).catch(() => []);
      frames.push({ url: safePath(frame.url()), isMain: frame === page.mainFrame(), aria, elements });
    }
    const dump = { url: safePath(page.url()), title: await page.title(), capturedAt: new Date().toISOString(), frames };
    fs.writeFileSync(`${base}.json`, JSON.stringify(dump, null, 2));
    fs.writeFileSync(
      `${base}.aria.txt`,
      frames.map((f) => `### frame ${f.url}${f.isMain ? ' (main)' : ''}\n${f.aria}`).join('\n\n')
    );
    fs.writeFileSync(`${base}.html`, await page.content());
    await page.screenshot({ path: `${base}.png`, fullPage: true, timeout: 15_000 }).catch(() => {});
    return { dump: `${base}.json`, aria: `${base}.aria.txt`, url: dump.url };
  },
};

// Runs inside the page: every element a selector could target.
function collectElements() {
  const sel =
    'button,a,input,textarea,select,[role],[contenteditable="true"],[data-testid],[data-test],[data-test-id],[data-qa],[aria-label],[placeholder]';
  const out = [];
  for (const el of document.querySelectorAll(sel)) {
    if (out.length >= 3000) break;
    const r = el.getBoundingClientRect();
    const attr = (n) => el.getAttribute(n) || undefined;
    out.push({
      tag: el.tagName.toLowerCase(),
      role: attr('role'),
      id: el.id || undefined,
      name: attr('name'),
      type: attr('type'),
      testid: attr('data-testid') || attr('data-test') || attr('data-test-id') || attr('data-qa'),
      ariaLabel: attr('aria-label'),
      ariaChecked: attr('aria-checked'),
      ariaPressed: attr('aria-pressed'),
      placeholder: attr('placeholder'),
      title: attr('title'),
      text: (el.innerText || '').trim().replace(/\s+/g, ' ').slice(0, 60) || undefined,
      visible: r.width > 0 && r.height > 0,
    });
  }
  return out;
}

async function setAvailability(ctx, target) {
  await ensureLoggedIn(ctx.page, ctx.hubUrl, structureTimeout(ctx));
  if ((await readAvailability(ctx.page, structureTimeout(ctx))) === target) return { state: target, changed: 'no' };
  await S.availabilityControl(ctx.page).click({ timeout: structureTimeout(ctx) });
  const reached = S.availabilityIs(ctx.page, target);
  const option = S.availabilityOption(ctx.page, target);
  try {
    await reached.or(option).first().waitFor({ state: 'visible', timeout: structureTimeout(ctx) });
  } catch (e) {
    if (!isTimeout(e)) throw e;
    throw selectorFailed('availabilityOption', `clicking the availability control neither switched to ${target} nor opened a menu`);
  }
  if (!(await reached.isVisible())) {
    await option.click({ timeout: structureTimeout(ctx) });
    try {
      await reached.waitFor({ state: 'visible', timeout: ctx.timeoutMs });
    } catch (e) {
      if (!isTimeout(e)) throw e;
      throw assertionFailed(`operator did not become ${target} within ${ctx.timeoutMs / 1000}s`);
    }
  }
  return { state: target, changed: 'yes' };
}
