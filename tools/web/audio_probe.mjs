// Audio-Probe (headless Chrome via CDP): misst AudioContext-Zustand und Ausgangspegel des Web-Exports.
// Aufruf: python3 -m http.server -d build 8123 &  GAME_URL=http://localhost:8123/index.html node tools/web/audio_probe.mjs
// AUTOPLAY=1 setzt --autoplay-policy=no-user-gesture-required. Exit 1, wenn nach dem Klick kein Pegel > -60 dBFS gemessen wird.
import { spawnChrome } from './chrome.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const CHROME = process.env.CHROME_BIN || process.env.HOME + '/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome';
const URL = process.env.GAME_URL || 'http://localhost:8000/index.html';
const PORT = 9352;
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'td-audio-'));
const args = ['--headless=new', '--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--remote-debugging-port=' + PORT, '--user-data-dir=' + dir, '--window-size=1280,720'];
if (process.env.AUTOPLAY) args.push('--autoplay-policy=no-user-gesture-required');
const p = spawnChrome(CHROME, [...args, 'about:blank'], { stdio: 'ignore' });
let targets;
for (let i = 0; i < 50; i++) {
  try { targets = await (await fetch(`http://localhost:${PORT}/json`)).json(); if (targets.find(t => t.type === 'page')) break; } catch {}
  await sleep(200);
}
const ws = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
let id = 0; const pending = new Map(); const logs = [];
ws.addEventListener('message', (e) => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
  if (m.method === 'Runtime.consoleAPICalled') logs.push(m.params.type + ': ' + m.params.args.map(a => a.value ?? a.description).join(' '));
  if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + JSON.stringify(m.params.exceptionDetails.exception?.description));
  if (m.method === 'Log.entryAdded') logs.push('LOG ' + m.params.entry.level + ' ' + m.params.entry.text);
});
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 720, deviceScaleFactor: 1, mobile: false });
// Hook: alle AudioContexts merken, Ausgang (destination) zusaetzlich in einen AnalyserNode spiegeln.
await send('Page.addScriptToEvaluateOnNewDocument', { source: `
  window.__ctxs = [];
  const AC = window.AudioContext;
  window.AudioContext = function (...a) {
    const c = new AC(...a); window.__ctxs.push(c);
    c.__an = c.createAnalyser(); c.__an.fftSize = 2048;
    return c;
  };
  window.AudioContext.prototype = AC.prototype;
  const oc = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (t, ...r) {
    if (t && this.context && t === this.context.destination && this.context.__an && this !== this.context.__an) { try { oc.call(this, this.context.__an); } catch (e) {} }
    return oc.call(this, t, ...r);
  };
  window.__peak = () => window.__ctxs.map(c => { const b = new Float32Array(2048); c.__an.getFloatTimeDomainData(b);
    let m = 0; for (const v of b) m = Math.max(m, Math.abs(v)); return { state: c.state, rate: c.sampleRate, base: c.baseLatency, peak_db: m > 0 ? 20 * Math.log10(m) : -Infinity }; });
  window.__maxdb = -Infinity; setInterval(() => { for (const r of window.__peak()) window.__maxdb = Math.max(window.__maxdb, r.peak_db); }, 50);
` });
await send('Page.navigate', { url: URL });
const ev = async (x) => (await send('Runtime.evaluate', { expression: x, returnByValue: true })).result?.result?.value;
const t0 = Date.now();
while (Date.now() - t0 < 90000) { await sleep(1000); if (await ev("!!document.querySelector('canvas') && document.querySelector('canvas').width>0 && !document.getElementById('status')?.offsetParent")) break; }
await sleep(4000);
const snap = async (l) => console.log(l, JSON.stringify(await ev('JSON.stringify({ctx: window.__peak(), maxdb: window.__maxdb})')));
await snap('vor Klick   ');
const click = async (x, y) => { for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
await ev('window.__maxdb = -Infinity');
await click(640, 400);   // Klick ins Hauptmenue
await sleep(6000);
await snap('nach Klick  ');
if (process.env.SANITY) {   // Pruefstand: Oszillator in denselben Kontext, Hook muss ihn messen
  await ev("(()=>{const c=window.__ctxs[0];const o=c.createOscillator();o.connect(c.destination);o.start();setTimeout(()=>o.stop(),1500);})()");
  await sleep(1000); await snap('Sanity(Osz) ');
}
const res = JSON.parse(await ev('JSON.stringify({maxdb: window.__maxdb, n: window.__ctxs.length, st: window.__ctxs.map(c=>c.state)})'));
console.log('Ergebnis', JSON.stringify(res));
console.log('Konsole:', process.env.ALLLOGS ? logs : logs.filter(l => /audio|sample|worklet|thread|warn/i.test(l)).slice(0, 15));
p.kill();
process.exit(typeof res.maxdb === "number" && res.maxdb > -60 ? 0 : 1);
