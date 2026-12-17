// node tests/studio-test.mjs: runs studio.mjs against a FAKE Elgato Studio socket on a free port (never the real 1864).
// The fake answers in the shapes the M4's Studio build 2230 gave on 7 Dec 2026 (read-only probe).
import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { execFile } from 'node:child_process';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname);
const STUDIO = path.join(here, '..', 'studio.mjs');
let fails = 0;
const check = (ok, m) => { console.log((ok ? 'PASS ' : 'FAIL ') + m); if (!ok) fails++; };

/** A minimal WebSocket server: text frames only, enough for JSON-RPC. */
function fakeStudio(state) {
  const sent = [];
  const socks = new Set();
  const server = createServer();
  server.on('close', () => {});
  server.socks = socks;
  server.on('upgrade', (req, sock) => {
    socks.add(sock);
    sock.on('close', () => socks.delete(sock));
    const accept = createHash('sha1').update(req.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
    sock.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    let buf = Buffer.alloc(0);
    sock.on('data', (d) => {
      buf = Buffer.concat([buf, d]);
      for (;;) {
        if (buf.length < 2) return;
        const op = buf[0] & 0x0f;
        let len = buf[1] & 0x7f, off = 2;
        if (len === 126) { if (buf.length < 4) return; len = buf.readUInt16BE(2); off = 4; }
        const masked = buf[1] & 0x80;
        const need = off + (masked ? 4 : 0) + len;
        if (buf.length < need) return;
        const mask = masked ? buf.subarray(off, off + 4) : null;
        const body = Buffer.from(buf.subarray(off + (masked ? 4 : 0), need));
        if (mask) for (let i = 0; i < body.length; i++) body[i] ^= mask[i % 4];
        buf = buf.subarray(need);
        if (op === 8) { sock.end(); return; }
        if (op !== 1) continue;
        const msg = JSON.parse(body.toString());
        sent.push(msg);
        const reply = answer(state, msg);
        const out = Buffer.from(JSON.stringify(reply));
        const head = out.length < 126 ? Buffer.from([0x81, out.length]) : Buffer.from([0x81, 126, out.length >> 8, out.length & 255]);
        sock.write(Buffer.concat([head, out]));
      }
    });
    sock.on('error', () => {});
  });
  return { server, sent };
}

function answer(state, { id, method, params }) {
  const ok = (result) => ({ jsonrpc: '2.0', id, result });
  const err = (code, message) => ({ jsonrpc: '2.0', id, error: { code, message } });
  if (method === 'getApplicationInfo') return ok({ appID: 'EST', build: 2230, interfaceRevision: 2, name: state.name ?? 'Elgato Studio', operatingSystem: 'mac', version: '2.0.0.2230' });
  if (method === 'getDevices') return ok({ devices: state.noPrompter ? [] : [{ deviceClass: 'prompter', deviceId: 'TESTPROMPTER01', deviceType: 'PROMPTER', name: 'Prompter', status: 'ready' }] });
  if (method === 'getProperty' || method === 'setProperty') {
    if (!(params.propertyId in state.props)) return err(-32602, `Property '${params.propertyId}' is not supported on device 'Prompter'.`);
    if (method === 'setProperty') state.props[params.propertyId] = params.value;
    return ok({ deviceId: params.deviceId, propertyId: params.propertyId, value: state.props[params.propertyId] });
  }
  return err(-32601, `Method not found: ${method}`);
}

const run = (port, verb, ...args) => new Promise((res) => {
  execFile(process.execPath, [STUDIO, verb, ...args], { env: { ...process.env, STUDIO_PORT: String(port) } }, (e, stdout) => res({ word: stdout.trim(), code: e ? e.code : 0 }));
});

async function withStudio(state, fn) {
  const { server, sent } = fakeStudio(state);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  try { await fn(server.address().port, sent); } finally { for (const s of server.socks) s.destroy(); await new Promise((r) => server.close(r)); }
}

await withStudio({ props: { contentMode: 2, isEnabled: true, scriptName: 'e01', brightness: 1, contrast: 0.5 } }, async (port, sent) => {
  let st = await run(port, 'status');
  check(st.word === JSON.stringify({ api: true, device: true, power: true, mode: 'script', script: 'e01', playing: false, brightness: 1, contrast: 0.5 }) && st.code === 0, `status: one JSON line for the row (${st.word})`);
  check(!sent.some((m) => m.method === 'setProperty'), 'status never sets anything');
  let r = await run(port, 'mode');
  check(r.word === 'script' && r.code === 0, `mode reads contentMode 2 as script (${r.word})`);
  r = await run(port, 'display');
  check(r.word === 'display' && r.code === 0, `display sets contentMode 0 and reads it back (${r.word})`);
  const set = sent.filter((m) => m.method === 'setProperty').at(-1);
  check(JSON.stringify(set?.params) === JSON.stringify({ deviceId: 'TESTPROMPTER01', propertyId: 'contentMode', value: 0 }), `setProperty params use deviceId/propertyId/value ${JSON.stringify(set?.params)}`);
  r = await run(port, 'chat');
  check(r.word === 'chat', `chat is contentMode 1 (${r.word})`);
  r = await run(port, 'script');
  check(r.word === 'script', `script is contentMode 2 (${r.word})`);
  r = await run(port, 'power-off');
  check(r.word === 'standby' && r.code === 0, `power-off sets isEnabled false (${r.word})`);
  r = await run(port, 'power');
  check(r.word === 'standby', `power reads it (${r.word})`);
  r = await run(port, 'power-on');
  check(r.word === 'on', `power-on (${r.word})`);
  r = await run(port, 'brightness');
  check(r.word === '1' && r.code === 0, `brightness prints the number (${r.word})`);
  r = await run(port, 'brightness-set', '100');
  check(r.word === '100' && r.code === 0, `brightness-set 100 reads it back (${r.word})`);
  const bset = sent.filter((m) => m.method === 'setProperty').at(-1);
  check(JSON.stringify(bset?.params) === JSON.stringify({ deviceId: 'TESTPROMPTER01', propertyId: 'brightness', value: 100 }), `brightness setProperty params ${JSON.stringify(bset?.params)}`);
  st = await run(port, 'status');
  check(JSON.parse(st.word).brightness === 100, 'status carries the new brightness');
  for (const bad of ['101', '-1', 'abc', '']) {
    const before = sent.length;
    r = await run(port, 'brightness-set', bad);
    check(r.code === 2 && !sent.slice(before).some((m) => m.method === 'setProperty'), `brightness-set "${bad}" is refused without touching Studio`);
  }
  r = await run(port, 'brightness-set');
  check(r.code === 2, 'brightness-set with no number is refused');
  r = await run(port, 'contrast');
  check(r.word === '0.5' && r.code === 0, `contrast prints the number (${r.word})`);
  r = await run(port, 'contrast-set', '0.75');
  check(r.word === '0.75' && r.code === 0, `contrast-set 0.75 reads it back (${r.word})`);
  const cset = sent.filter((m) => m.method === 'setProperty').at(-1);
  check(JSON.stringify(cset?.params) === JSON.stringify({ deviceId: 'TESTPROMPTER01', propertyId: 'contrast', value: 0.75 }), `contrast setProperty passes the number through ${JSON.stringify(cset?.params)}`);
  r = await run(port, 'contrast-set', '1.0');
  check(r.word === '1' && r.code === 0, `contrast-set 1.0 (${r.word})`);
  for (const bad of ['abc', '']) {
    const before = sent.length;
    r = await run(port, 'contrast-set', bad);
    check(r.code === 2 && !sent.slice(before).some((m) => m.method === 'setProperty'), `contrast-set "${bad}" is refused without touching Studio`);
  }
  check(!sent.some((m) => /Prompter(Property|TextSource)|getAvailablePrompter/.test(m.method)), 'no Camera Hub method is ever sent');
});

await withStudio({ noPrompter: true, props: {} }, async (port) => {
  check((await run(port, 'mode')).word === 'none', 'no Prompter connected: mode says none');
  check((await run(port, 'brightness')).word === 'none' && (await run(port, 'contrast')).word === 'none', 'no Prompter: brightness and contrast say none');
  check((await run(port, 'status')).word === '{"api":true,"device":false}', 'no Prompter connected: status says device false');
  const r = await run(port, 'script');
  check(r.word === 'no-prompter' && r.code === 1, `no Prompter: a change fails with no-prompter (${r.word})`);
});

await withStudio({ name: 'Elgato Camera Hub', props: {} }, async (port) => {
  check((await run(port, 'mode')).word === 'off', 'another app on the port is not Studio: off');
});

// Nothing listening at all.
const { server } = fakeStudio({ props: {} });
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const dead = server.address().port;
await new Promise((r) => server.close(r));
check((await run(dead, 'mode')).word === 'off', 'Studio not running: mode says off');
check((await run(dead, 'brightness')).word === 'off', 'Studio not running: brightness says off');
check((await run(dead, 'status')).word === '{"api":false}', 'Studio not running: status says api false');
const r = await run(dead, 'power-on');
check(r.word === 'studio-off' && r.code === 1, `Studio not running: power-on fails with studio-off (${r.word})`);

console.log(fails === 0 ? 'ALL PASS' : `${fails} FAILED`);
process.exit(fails === 0 ? 0 : 1);
