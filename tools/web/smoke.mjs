// Web-Smoke-Test: laedt den Export unter GAME_URL in headless Chrome, prueft Konsolenfehler und
// dass die Godot-Engine startet (Canvas sichtbar, Ladebalken weg). Optional Screenshot: SHOT=/pfad.png
// Aufruf: python3 -m http.server -d build 8000 &  GAME_URL=http://localhost:8000/index.html node tools/web/smoke.mjs
// Solo-Lauf je Modus: SOLO=8 MODE=maul|rogue node tools/web/smoke.mjs   (SHOT=/pfad.png speichert einen Screenshot)
// Node >= 22, Chrome (CHROME_BIN, Standard: Playwright-Cache). Exit 1 bei Fehlern.
import { spawnChrome } from './chrome.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const CHROME = process.env.CHROME_BIN || process.env.HOME + '/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome';
const URL = process.env.GAME_URL || 'http://localhost:8000/index.html';
const PORT = 9351;
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'td-smoke-'));
const p = spawnChrome(CHROME, ['--headless=new', '--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--remote-debugging-port=' + PORT, '--user-data-dir=' + dir, '--window-size=1280,720', ...(process.env.CHROME_ARGS ? process.env.CHROME_ARGS.split(' ') : []), 'about:blank'], { stdio: 'ignore' });
let targets;
for (let i = 0; i < 50; i++) {
  try { targets = await (await fetch(`http://localhost:${PORT}/json`)).json(); if (targets.find(t => t.type === 'page')) break; } catch {}
  await sleep(200);
}
const ws = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
let id = 0; const pending = new Map(); const errors = [];
ws.addEventListener('message', (e) => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
  if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error')
    errors.push(m.params.args.map(a => a.value ?? a.description).join(' '));
  if (m.method === 'Runtime.exceptionThrown') errors.push('EXC ' + JSON.stringify(m.params.exceptionDetails.exception?.description));
  if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') errors.push('LOG ' + m.params.entry.text + ' ' + (m.params.entry.url || ''));
});
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable');
const W = Number(process.env.WIDTH || 1280), H = Number(process.env.HEIGHT || 720);   // Viewport (z.B. 1200x630 fuer das OG-Bild)
await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false });
await send('Page.navigate', { url: URL });
const ev = async (x) => (await send('Runtime.evaluate', { expression: x, returnByValue: true })).result?.result?.value;
let ok = false; const t0 = Date.now();
while (Date.now() - t0 < 90000) {
  await sleep(1000);
  ok = await ev("(()=>{const c=document.querySelector('canvas');return !!c && c.width>0 && getComputedStyle(c).display!=='none' && !document.getElementById('status')?.offsetParent})()");
  if (ok) break;
}
await sleep(4000);
console.log(`Canvas bereit: ${ok} nach ${Date.now() - t0} ms; Titel: ${await ev('document.title')}`);
const click = async (x, y) => { for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased'])
  await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
if (process.env.SOLO) {   // Solo-Start anklicken (bei 1280x720: Moduswahl y~291, "Solo" y~347, 48,2 % Hoehe).
  // MODE=maul|versus|rogue|hero waehlt vorher den Modus im Hauptmenue (vier Knoepfe: Maul, Versus, Rogue, Hero Line Wars). Aendert sich das Menue-Layout,
  // MODE_Y/SOLO_Y (Pixel) anpassen. Danach Kartengenerierung/Tutorial abwarten.
  const mode = process.env.MODE || 'maul';
  const my = Number(process.env.MODE_Y || Math.round(H * 0.404));
  await click(W / 2 + ({ maul: -199, versus: -66, rogue: 66, hero: 199 }[mode] ?? -199), my);   // vier Modus-Knoepfe (520 px breit)
  await sleep(500);
  await click(W / 2, Number(process.env.SOLO_Y || Math.round(H * 0.482)));
  await sleep(Number(process.env.SOLO) * 1000);
  console.log('Modus: ' + mode);
  // ACTIONS='[{"x":400,"y":300},{"key":"1","code":"Digit1","vk":49},{"x":500,"y":300,"right":true}]': Klicks/Tasten im Spiel (Hero-Steuerung testen)
  for (const a of JSON.parse(process.env.ACTIONS || '[]')) {
    if (a.key) {
      for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: a.key, code: a.code, windowsVirtualKeyCode: a.vk, text: type === 'keyDown' ? a.key : undefined, modifiers: a.shift ? 8 : 0 });
    } else {
      const btn = a.right ? 'right' : 'left';
      for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased'])
        await send('Input.dispatchMouseEvent', { type, x: a.x, y: a.y, button: btn, clickCount: 1 });
    }
    await sleep(a.wait ?? 700);
  }
}
if (process.env.SHOT) {
  const r = await send('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(process.env.SHOT, Buffer.from(r.result.data, 'base64'));
}
const bad = errors.filter(e => !/GPU stall|swiftshader/i.test(e));
console.log('Konsolenfehler:', bad.length ? bad : 'keine');
p.kill();
process.exit(ok && bad.length === 0 ? 0 : 1);
