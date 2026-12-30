#!/usr/bin/env node
// Editor backend tests: runs the staged editor-server.js off the TV.
//
//   usage: node tests/editor-server/run.js <stage-dir>
//
// The server is started exactly as on the TV, with three differences supplied from outside:
// a fake `luna-send` on PATH (the app list), and the layout, key-binding and password files
// redirected into a temporary directory through the LGHOME_* environment variables.
'use strict';
const fs = require('fs'), os = require('os'), path = require('path'), http = require('http'), cp = require('child_process');

const stage = path.resolve(process.argv[2] || '');
if (!fs.existsSync(path.join(stage, 'editor-server.js'))) { console.error('usage: run.js <stage-dir>'); process.exit(2); }
const SELF = JSON.parse(fs.readFileSync(path.join(stage, 'appinfo.json'), 'utf8')).id;

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'editor-test-'));
const bin = path.join(tmp, 'bin'); fs.mkdirSync(bin);
const LAYOUT = path.join(tmp, 'cfg', 'home.json'), KB = path.join(tmp, 'keybinds.json'), PW = path.join(tmp, 'editor.pw');
const APPS = [[SELF, 'Home'], ['org.example.video', 'Video'], ['org.example.music', 'Music'], ['com.webos.app.browser', 'Web Browser']];
const lunaSend = apps => '#!/bin/sh\ncase "$*" in *listLaunchPoints*) echo \'' +
  JSON.stringify({ returnValue: true, launchPoints: apps.map(([id, title]) => ({ id, title })) }) + '\' ;; *) echo \'{"returnValue":true}\' ;; esac\n';
fs.writeFileSync(path.join(bin, 'luna-send'), lunaSend(APPS), { mode: 0o755 });
// the same browsers as the navigation bench (tests/nav/run.py)
function findBrowser() {
  const cands = [process.env.CHROME, '/Applications/Chromium.app/Contents/MacOS/Chromium', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'];
  for (const c of cands) if (c && fs.existsSync(c)) return c;
  for (const n of ['google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser']) {
    const r = cp.spawnSync('sh', ['-c', 'command -v ' + n], { encoding: 'utf8' }); if (r.status === 0 && r.stdout.trim()) return r.stdout.trim();
  }
  return null;
}
// the page as the browser built it, once its scripts have run (virtual time lets its requests finish)
function dumpDom(browser, url) {
  const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'editor-dom-'));
  const r = cp.spawnSync(browser, ['--headless=new', '--disable-gpu', '--no-first-run', '--no-sandbox', '--user-data-dir=' + prof,
    '--virtual-time-budget=5000', '--dump-dom', url], { encoding: 'utf8', timeout: 60000, maxBuffer: 16 * 1024 * 1024 });
  fs.rmSync ? fs.rmSync(prof, { recursive: true, force: true }) : fs.rmdirSync(prof, { recursive: true });
  return r.stdout || '';
}
fs.writeFileSync(KB, JSON.stringify({ '773': { action: 'launch', id: SELF }, '1037': { action: 'launch', id: 'org.example.video' } }));

const PORT = 18600 + (process.pid % 1000);
const srv = cp.spawn(process.execPath, [path.join(stage, 'editor-server.js'), String(PORT)], {
  env: Object.assign({}, process.env, { PATH: bin + path.delimiter + process.env.PATH, LGHOME_LAYOUT: LAYOUT, LGHOME_KEYBINDS: KB, LGHOME_PWFILE: PW }),
  stdio: 'ignore' });

function req(method, url, body) {
  return new Promise((res, rej) => {
    // one connection per request: a kept-alive one would be closed by the server while the browser check runs
    const r = http.request({ host: '127.0.0.1', port: PORT, path: url, method, agent: false }, m => {
      let d = ''; m.on('data', c => d += c); m.on('end', () => res({ status: m.statusCode, location: m.headers.location, body: d }));
    });
    r.on('error', rej); if (body) r.write(body); r.end();
  });
}
const get = u => req('GET', u), json = async u => JSON.parse((await get(u)).body);
const results = [];
const check = (name, ok, got) => results.push({ name, ok: !!ok, got });

(async () => {
  for (let i = 0; i < 50; i++) { try { await get('/'); break; } catch (e) { await new Promise(r => setTimeout(r, 100)); } }

  // disarmed: no password file yet
  check('disarmed: the bare URL shows the password form', (await get('/')).status === 200, (await get('/')).status);
  check('disarmed: the API is refused', (await get('/api/apps?pw=ANYTHING')).status === 401, (await get('/api/apps?pw=ANYTHING')).status);

  fs.writeFileSync(PW, 'ABC123');            // what opening the Customize popup does
  let r = await get('/?pw=WRONG1');
  check('a wrong password redirects to the clean login URL', r.status === 302 && r.location === '/', [r.status, r.location]);
  r = await get('/?pw=ABC123');
  check('the right password serves the editor', r.status === 200 && /Home Editor/.test(r.body), r.status);
  check('the served editor carries no unreplaced token', !/__APP_[A-Z_]*__/.test(r.body), 'token found');

  const apps = await json('/api/apps?pw=ABC123');
  check('the app list never contains this app', !apps.some(a => a.id === SELF) && apps.length === APPS.length - 1, apps.map(a => a.id));

  let cfg = await json('/api/config?pw=ABC123');
  const qa = Object.fromEntries(cfg.quickAccess.map(q => [q.code, q]));
  check('no saved layout: remote keys come from the real key bindings', qa[1037].target === 'org.example.video' && qa[1042].target === null && qa[1044].target === null, cfg.quickAccess.map(q => q.target));
  check('no saved layout: the Rakuten key is labelled "Rakuten TV"', qa[1044].icon === 'Rakuten TV' && qa[1044].button === 'Rakuten TV', [qa[1044].button, qa[1044].icon]);
  check('no saved layout: apps bound to a key, and this app, are not in the grid',
    !cfg.items.some(i => i.id === 'org.example.video' || i.id === SELF) && cfg.items.some(i => i.id === 'org.example.music'), cfg.items.map(i => i.id));

  const layout = Object.assign({}, cfg, { hidden: ['com.webos.app.browser'], _keybinds: { '1042': { action: 'launch', id: 'org.example.music' } } });
  r = await req('POST', '/api/save?pw=ABC123', JSON.stringify(layout));
  const saved = JSON.parse(fs.readFileSync(LAYOUT, 'utf8')), binds = JSON.parse(fs.readFileSync(KB, 'utf8'));
  check('save: the layout is written, without the key bindings', r.status === 200 && saved.hidden[0] === 'com.webos.app.browser' && !('_keybinds' in saved), [r.status, Object.keys(saved)]);
  check('save: key bindings are merged, the Home (773) one survives',
    binds['773'] && binds['773'].id === SELF && binds['1037'].id === 'org.example.video' && binds['1042'].id === 'org.example.music', Object.keys(binds));
  cfg = await json('/api/config?pw=ABC123');
  check('after a save the saved layout is what the editor opens', cfg.hidden && cfg.hidden[0] === 'com.webos.app.browser', cfg.hidden);

  await get('/api/capture/arm?pw=ABC123');
  let st = await json('/api/capture/state?pw=ABC123');
  check('capture: armed, and the save counter moved', st.armed === true && st.rev === 1, st);
  await get('/api/capture/report?pw=ABC123&code=403');
  st = await json('/api/capture/state?pw=ABC123');
  check('capture: the reported key code is relayed once', st.armed === false && st.code === 403, st);

  check('icons are public but only from the icon folder', (await get('/ic/..%2Feditor-server.js')).status === 404, (await get('/ic/..%2Feditor-server.js')).status);

  // the page itself, opened in a headless browser against this backend: an app installed after the
  // layout was saved (it is in the app list, nowhere in the layout) must show up, where the setting says
  const browser = findBrowser();
  if (!browser) check('editor page: a Chromium-family browser is needed (set CHROME)', false, 'none found');
  else {
    fs.writeFileSync(path.join(bin, 'luna-send'), lunaSend(APPS.concat([['org.example.late', 'Latecomer']])), { mode: 0o755 });
    const zone = dom => { const at = s => dom.indexOf(s), i = at('data-id="org.example.late"');
      return i < 0 ? 'absent' : i > at('id="trash"') ? 'hidden' : i > at('id="tray"') && i < at('id="fpanel"') ? 'grid' : 'elsewhere'; };
    const box = dom => (/<input[^>]*id="newapps"[^>]*>/.exec(dom) || [''])[0];
    let dom = dumpDom(browser, `http://127.0.0.1:${PORT}/?pw=ABC123`);
    check('editor page: a newly installed app is offered in the grid by default', zone(dom) === 'grid' && /checked/.test(box(dom)), [zone(dom), box(dom)]);
    fs.writeFileSync(LAYOUT, JSON.stringify(Object.assign({}, JSON.parse(fs.readFileSync(LAYOUT, 'utf8')), { newApps: 'hide' })));
    dom = dumpDom(browser, `http://127.0.0.1:${PORT}/?pw=ABC123`);
    check('editor page: with newApps "hide" it waits in the Hidden zone, and the setting shows unticked', zone(dom) === 'hidden' && box(dom) !== '' && !/checked/.test(box(dom)), [zone(dom), box(dom)]);
  }

  fs.unlinkSync(PW);                         // what closing the popup does
  check('disarmed again: the API is refused', (await get('/api/apps?pw=ABC123')).status === 401, (await get('/api/apps?pw=ABC123')).status);
})().catch(e => check('test run', false, String(e && e.stack || e))).then(() => {
  srv.kill();
  fs.rmSync ? fs.rmSync(tmp, { recursive: true, force: true }) : fs.rmdirSync(tmp, { recursive: true });
  const bad = results.filter(t => !t.ok);
  for (const t of bad) console.log('   FAIL', t.name, '| got', JSON.stringify(t.got));
  console.log(`editor server: ${results.length - bad.length}/${results.length}` + (bad.length ? '  — FAILED' : ''));
  process.exit(bad.length ? 1 : 0);
});
