// Browser-E2E fuer den Koop (M4): zwei Chrome-Instanzen spielen 400 Ticks im Lockstep ueber WebRTC.
// Voraussetzung: Web-DEBUG-Export (godot --export-debug Web build/index.html; der Hook ist im Release-Build aus) unter GAME_URL (z.B. python3 -m http.server -d build 8010), Node >= 22, Chrome (CHROME_BIN).
// Nutzt den Dev-Hook ?nettest=host|join (scripts/net/web_selftest.gd). Exit-Code 1, wenn die Hashes abweichen.
import { spawnChrome } from '../web/chrome.mjs';
import fs from 'node:fs';
const CHROME = process.env.CHROME_BIN || process.env.HOME + '/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome';
const URL = process.env.GAME_URL || 'http://localhost:8010/index.html';
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

async function launch(port, role) {
  const dir = fs.mkdtempSync('/tmp/td-maul-chr-');
  const p = spawnChrome(CHROME, ['--headless=new', '--no-sandbox', '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
    '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--window-size=800,600',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding',
    URL + '?nettest=' + role], { stdio: 'ignore' });
  let targets;
  for (let i = 0; i < 50; i++) {
    try { targets = await (await fetch(`http://localhost:${port}/json`)).json(); if (targets.find(t => t.type === 'page')) break; } catch {}
    await sleep(200);
  }
  const page = targets.find(t => t.type === 'page');
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise(r => ws.addEventListener('open', r));
  let id = 0; const pending = new Map(); const logs = [];
  ws.addEventListener('message', (e) => {
    const m = JSON.parse(e.data);
    if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
    if (m.method === 'Runtime.consoleAPICalled') logs.push(m.params.args.map(a => a.value ?? a.description).join(' '));
    if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + JSON.stringify(m.params.exceptionDetails.exception?.description));
  });
  const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
  await send('Runtime.enable');
  const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }); return r.result?.result?.value; };
  return { p, ev, logs, kill: () => p.kill() };
}

const host = await launch(9341, 'host');
const join = await launch(9342, 'join');
try {
  const t0 = Date.now();
  let offer = '';
  while (!offer && Date.now() - t0 < 60000) { offer = await host.ev('window.__code || ""'); await sleep(500); }
  console.log('offer code length', offer.length, 'after', Date.now() - t0, 'ms');
  await join.ev(`window.__remote = ${JSON.stringify(offer)}`);
  let answer = '';
  while (!answer && Date.now() - t0 < 60000) { answer = await join.ev('window.__code || ""'); await sleep(500); }
  console.log('answer code length', answer.length);
  await host.ev(`window.__remote = ${JSON.stringify(answer)}`);
  let rh = '', rj = '';
  while ((!rh || !rj) && Date.now() - t0 < 120000) {
    rh = await host.ev('window.__result ? JSON.stringify(window.__result) : ""');
    rj = await join.ev('window.__result ? JSON.stringify(window.__result) : ""');
    await sleep(500);
  }
  console.log('host result', rh);
  console.log('join result', rj);
  const ok = !!(rh && rj && JSON.parse(rh).hash === JSON.parse(rj).hash);
  console.log('equal hash:', ok);
  process.exitCode = ok ? 0 : 1;
  console.log('host logs', host.logs.slice(-8));
  console.log('join logs', join.logs.slice(-8));
} finally {
  host.kill(); join.kill();
}
