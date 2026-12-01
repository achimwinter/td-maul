// Web-Messwert Wegsuche (#4): oeffnet den Web-DEBUG-Export mit ?nettest=bench in headless Chrome und gibt die
// mittleren Mikrosekunden je Bau-Probe (Schnellpfad / volle BFS) aus window.__result aus.
// Aufruf: tools/web/build.sh debug; python3 -m http.server -d build-debug 8011 &
//         GAME_URL=http://localhost:8011/index.html node tools/web/bench.mjs   (Node >= 22, Chrome via CHROME_BIN)
import { spawnChrome } from './chrome.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const CHROME = process.env.CHROME_BIN || process.env.HOME + '/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome';
const URL = (process.env.GAME_URL || 'http://localhost:8011/index.html') + '?nettest=bench';
const PORT = 9361;
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'td-bench-'));
const p = spawnChrome(CHROME, ['--headless=new', '--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--remote-debugging-port=' + PORT, '--user-data-dir=' + dir, '--window-size=800,600', URL], { stdio: 'ignore' });
let targets;
for (let i = 0; i < 50; i++) {
  try { targets = await (await fetch(`http://localhost:${PORT}/json`)).json(); if (targets.find(t => t.type === 'page')) break; } catch {}
  await sleep(200);
}
const ws = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
await new Promise(r => ws.addEventListener('open', r));
let id = 0; const pending = new Map();
ws.addEventListener('message', (e) => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } });
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await send('Runtime.enable');
let res = null;
for (let i = 0; i < 120 && !res; i++) {
  await sleep(1000);
  const r = await send('Runtime.evaluate', { expression: 'JSON.stringify(window.__result || null)', returnByValue: true });
  res = JSON.parse(r.result?.result?.value || 'null');
}
p.kill();
console.log('Web-Messwert Wegsuche:', res);
process.exit(res && res.us_fast !== undefined ? 0 : 1);
