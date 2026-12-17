// node studio.mjs status|mode|display|script|chat|power|power-on|power-off|brightness|brightness-set <0-100>|contrast|contrast-set <n>
// Elgato Studio 2.0's control socket (JSON-RPC over WebSocket, ws://127.0.0.1:1864); Camera Hub's old API is retired
// (7 Dec 2026). Shapes from the M4's Studio build 2230: getApplicationInfo → {name:"Elgato Studio",…}, getDevices →
// {devices:[{deviceClass:"prompter",deviceId,…}]}, get/setProperty {deviceId, propertyId, value}.
// Prints one word:
//   mode:  off (Studio not answering) | none (no Prompter) | display | chat | script
//   power: off (Studio not answering) | none | on | standby
//   status: one JSON line for the Prompter row: {"api":…,"device":…,"power":…,"mode":…,"script":…,"playing":…}
//           (api false when Studio does not answer). Read-only, always exit 0. "brightness" is 0-100 or null.
//   brightness: the Prompter's brightness number (off | none like mode); brightness-set <n>: sets it, reads it back, prints it.
// Exit 0 on an answer, 1 when a change failed or Studio is off (word "studio-off").
// STUDIO_PORT overrides the port (tests).
const PORT = Number(process.env.STUDIO_PORT || 1864);
const MODES = ['display', 'chat', 'script'];
const want = process.argv[2] || 'mode';
const READS = ['mode', 'power', 'brightness', 'contrast'];  // read-only verbs: Studio off or no Prompter is an answer, not a failure
let id = 0;

function call(ws, method, params) {
  return new Promise((res, rej) => {
    const my = ++id;
    const t = setTimeout(() => rej(new Error('timeout')), 3000);
    ws.addEventListener('message', function h(ev) {
      let m;
      try { m = JSON.parse(ev.data); } catch { return; }
      if (m.id !== my) return;
      clearTimeout(t); ws.removeEventListener('message', h);
      m.error ? rej(new Error(m.error.message)) : res(m.result);
    });
    ws.send(JSON.stringify({ jsonrpc: '2.0', id: my, method, ...(params ? { params } : {}) }));
  });
}

function open() {
  return new Promise((res, rej) => {
    const ws = new WebSocket(`ws://127.0.0.1:${PORT}`);
    const t = setTimeout(() => { try { ws.close(); } catch {} rej(new Error('no answer')); }, 1500);
    ws.onopen = () => { clearTimeout(t); res(ws); };
    ws.onerror = () => { clearTimeout(t); rej(new Error('refused')); };
  });
}

const out = (word, code = 0) => { console.log(word); process.exit(code); };

let ws;
try {
  ws = await open();
  const info = await call(ws, 'getApplicationInfo');
  if (info?.name !== 'Elgato Studio') throw new Error('not Studio');
} catch {
  if (want === 'status') out(JSON.stringify({ api: false }));
  out(READS.includes(want) ? 'off' : 'studio-off', READS.includes(want) ? 0 : 1);
}
try {
  const r = await call(ws, 'getDevices');
  const p = (r?.devices || []).find((d) => d.deviceClass === 'prompter');
  if (!p && want === 'status') out(JSON.stringify({ api: true, device: false }));
  if (!p) out(READS.includes(want) ? 'none' : 'no-prompter', READS.includes(want) ? 0 : 1);
  const deviceId = p.deviceId;
  const get = async (propertyId) => (await call(ws, 'getProperty', { deviceId, propertyId }))?.value;
  const set = (propertyId, value) => call(ws, 'setProperty', { deviceId, propertyId, value });
  if (want === 'status') {
    const read = async (propertyId) => { try { return await get(propertyId); } catch { return null; } };
    const mode = MODES[await read('contentMode')] || 'unknown';
    const script = String((await read('scriptName')) ?? '').trim();
    out(JSON.stringify({ api: true, device: true, power: await read('isEnabled'), mode, script, playing: (await read('isScriptPlaying')) === true, brightness: (await read('brightness')) ?? null, contrast: (await read('contrast')) ?? null }));
  }
  if (want === 'mode') out(MODES[await get('contentMode')] || 'unknown');
  if (MODES.includes(want)) {
    await set('contentMode', MODES.indexOf(want));
    const now = MODES[await get('contentMode')];
    out(now === want ? now : 'failed', now === want ? 0 : 1);
  }
  if (want === 'power') out((await get('isEnabled')) ? 'on' : 'standby');
  if (want === 'power-on' || want === 'power-off') {
    const on = want === 'power-on';
    await set('isEnabled', on);
    const now = await get('isEnabled');
    out(now === on ? (on ? 'on' : 'standby') : 'failed', now === on ? 0 : 1);
  }
  if (want === 'brightness') out(String(await get('brightness')));
  if (want === 'brightness-set') {
    const n = Number(process.argv[3]);
    if (process.argv[3] === undefined || process.argv[3] === '' || !Number.isInteger(n) || n < 0 || n > 100) out('usage: studio.mjs brightness-set <0-100>', 2);
    await set('brightness', n);
    const now = await get('brightness');
    out(String(now), now === n ? 0 : 1);
  }
  // contrast reads 0.5 today; the scale (0.0-1.0?) is NOT proven, so the number is passed through untouched (any finite number).
  if (want === 'contrast') out(String(await get('contrast')));
  if (want === 'contrast-set') {
    const raw = process.argv[3];
    const n = Number(raw);
    if (raw === undefined || raw.trim() === '' || !Number.isFinite(n)) out('usage: studio.mjs contrast-set <number>', 2);
    await set('contrast', n);
    const now = await get('contrast');
    out(String(now), Math.abs(now - n) < 1e-9 ? 0 : 1);
  }
  out('usage: studio.mjs status|mode|display|script|chat|power|power-on|power-off|brightness|brightness-set <0-100>|contrast|contrast-set <n>', 2);
} catch {
  if (want === 'status') out(JSON.stringify({ api: false }));
  out('failed', 1);
}
