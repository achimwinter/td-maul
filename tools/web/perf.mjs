// Last-Messung im Web-DEBUG-Export (headless Chrome via CDP): Frame-/Sim-/Zeichenzeit je Phase + Audio-Unterlaeufe.
// Aufruf: tools/web/build.sh debug; python3 -m http.server -d build-debug 8011 &
//   GAME_URL=http://localhost:8011/index.html TOWERS=120 ENEMIES=150 SECS=8 REDUCE=0 node tools/web/perf.mjs
// Audio: ein AudioWorklet (laeuft im Audio-Thread, unabhaengig vom blockierten Hauptthread) zaehlt Render-Bloecke
// (128 Frames) mit exakt 0.0 am Ausgang, nachdem die Musik lief. Die Musik hat keine digitale Stille => jeder
// Nullblock ist ein Puffer-Unterlauf. SwiftShader (Software-GL) macht die absoluten ms groesser als auf echter GPU;
// belastbar sind die Verhaeltnisse zwischen Phasen/Staenden und die Unterlaufzahl.
import { spawnChrome } from './chrome.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const CHROME = process.env.CHROME_BIN || process.env.HOME + '/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome';
const q = `?nettest=perf&towers=${process.env.TOWERS || 120}&enemies=${process.env.ENEMIES || 150}&secs=${process.env.SECS || 8}&reduce=${process.env.REDUCE || 0}&audio=${process.env.AUDIO || 0}&stalls=${process.env.STALLS || '0,10,20,40'}&spam=${process.env.SPAM || 0}&only=${process.env.ONLY || ''}`;
const URL = (process.env.GAME_URL || 'http://localhost:8011/index.html') + q;
const PORT = 9363;
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'td-perf-'));
const p = spawnChrome(CHROME, ['--headless=new', '--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--autoplay-policy=no-user-gesture-required', '--remote-debugging-port=' + PORT, '--user-data-dir=' + dir, `--window-size=${process.env.W || 1280},${process.env.H || 720}`, 'about:blank'], { stdio: 'ignore' });
let targets;
for (let i = 0; i < 50; i++) {
  try { targets = await (await fetch(`http://localhost:${PORT}/json`)).json(); if (targets.find(t => t.type === 'page')) break; } catch {}
  await sleep(200);
}
const ws = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
let id = 0; const pending = new Map();
const logs = [];
ws.addEventListener('message', (e) => { const m = JSON.parse(e.data); if (m.method === 'Runtime.consoleAPICalled' && /./.test(JSON.stringify(m.params.args))) logs.push(m.params.args.map(a => a.value ?? a.description).join(' ')); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } });
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (x) => (await send('Runtime.evaluate', { expression: x, returnByValue: true })).result?.result?.value;
await send('Runtime.enable'); await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: +(process.env.W || 1280), height: +(process.env.H || 720), deviceScaleFactor: 1, mobile: false });
await send('Page.addScriptToEvaluateOnNewDocument', { source: `
  window.__marks = []; window.__mark = (n) => window.__marks.push([n, window.__au.blocks, window.__au.zero, window.__au.runs]);
  window.__ctxs = []; window.__au = { blocks: 0, zero: 0, runs: 0, started: 0, lastZero: false };
  const AC = window.AudioContext;
  const code = 'class Z extends AudioWorkletProcessor{constructor(){super();this.n=0;this.z=0;this.r=0;this.s=0;this.lz=false;this.t=0}' +
   'process(i){const ch=i[0]&&i[0][0];let nz=false;if(ch){for(let k=0;k<ch.length;k++){if(ch[k]!==0){nz=true;break}}}' +
   'if(nz)this.s=1;if(this.s){this.n++;const zz=!nz;if(zz){this.z++;if(!this.lz)this.r++}this.lz=zz}' +
   'if(++this.t%64==0)this.port.postMessage({n:this.n,z:this.z,r:this.r});return true}}registerProcessor("zc",Z)';
  window.AudioContext = function (...a) {
    const c = new AC(...a); window.__ctxs.push(c);
    const url = URL.createObjectURL(new Blob([code], { type: 'text/javascript' }));
    c.__ready = c.audioWorklet.addModule(url).then(() => {
      const n = new AudioWorkletNode(c, 'zc', { numberOfInputs: 1, numberOfOutputs: 0 });
      n.port.onmessage = (e) => { window.__au.blocks = e.data.n; window.__au.zero = e.data.z; window.__au.runs = e.data.r; };
      c.__tap = n;
    });
    return c;
  };
  window.AudioContext.prototype = AC.prototype;
  const oc = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (t, ...r) {
    if (t && this.context && t === this.context.destination && this.context.__tap) { try { oc.call(this, this.context.__tap); } catch (e) {} }
    return oc.call(this, t, ...r);
  };
` });
await send('Page.navigate', { url: URL });
const click = async (x, y) => { for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
await sleep(3000);
await click(300, 300);   // erste Eingabe: Audio.gd startet Musik/Ambiente
let res = null; let au0 = null;
for (let i = +(process.env.WAIT || 120); i > 0 && !res; i--) {
  await sleep(1000);
  if (i === 6) au0 = JSON.parse(await ev('JSON.stringify(window.__au)'));
  res = JSON.parse((await ev('JSON.stringify(window.__result || null)')) || 'null');
}
const au = JSON.parse(await ev('JSON.stringify(window.__au)'));
const info = JSON.parse(await ev('JSON.stringify(window.__ctxs.map(c=>({state:c.state,rate:c.sampleRate,base:c.baseLatency,out:c.outputLatency})))'));
const marks = JSON.parse(await ev('JSON.stringify(window.__marks)'));
if (!res) console.error(await ev('document.body.innerText.slice(0,500)'));
p.kill(); if (!res) console.error(logs.slice(0, 10).join('\n'));
const phases = marks.slice(0, -1).map((m, i) => ({ phase: m[0], blocks: marks[i + 1][1] - m[1], zero_blocks: marks[i + 1][2] - m[2], underruns: marks[i + 1][3] - m[3] }));
console.log(JSON.stringify({ query: q, audio_phases: phases, result: res, audio: au, audio_at_6s: au0, ctx: info }, null, 1));
process.exit(res ? 0 : 1);
