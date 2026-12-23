#!/usr/bin/env node
// Ephemeral editor backend for the lghome launcher.
// Started by the launcher ONLY while the Customize popup is open (as root, via HBC exec),
// and killed when the popup closes. Gated by a one-time password.
//   usage: node editor-server.js <one-time-password> [port]
'use strict';
const http = require('http');
const fs   = require('fs');
const cp   = require('child_process');
const path = require('path');

const PORT = parseInt(process.argv[2] || '8600', 10);
const DIR  = __dirname;                                   // the launcher app directory
// Persist OUTSIDE the app dir so it survives app reinstalls (the app dir is wiped on reinstall).
const HOME = process.env.LGHOME_LAYOUT || '/home/root/.config/lghome/home.json';
const KB   = process.env.LGHOME_KEYBINDS || '/home/root/.config/lginputhook/keybinds.json';
const APP_BASE = '__APP_BASE_ID__';                         // never list any flavor of this app
// (the three paths can be overridden through the environment: that is how the tests run it off the TV)
// This process runs persistently (started at boot, since HBC exec cannot keep a daemon alive),
// but is DISARMED unless the launcher has written a one-time password to this file while the
// Customize popup is open. No file / empty file  ->  every request is refused.
const PWFILE = process.env.LGHOME_PWFILE || '/tmp/lghome-editor.pw';
function currentPw(){ try { return fs.readFileSync(PWFILE, 'utf8').trim(); } catch (e) { return ''; } }
let capture = { armed:false, code:null };   // remote-key capture relay state
let saveRev = 0;                            // bumped on every save, so the launcher can repaint live

function luna(uri, params) {
  try { return JSON.parse(cp.execFileSync('luna-send', ['-n', '1', uri, JSON.stringify(params || {})], { encoding: 'utf8' })); }
  catch (e) { return {}; }
}
function send(res, code, type, body) {
  res.writeHead(code, { 'content-type': type, 'access-control-allow-origin': '*', 'cache-control': 'no-store' });
  res.end(body);
}

http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  const want = currentPw();                                  // armed only while the popup is open
  const authed = want !== '' && u.searchParams.get('pw') === want;

  // app icons are public (needed by <img>), everything else is password-gated
  if (u.pathname.indexOf('/ic/') === 0) {
    try { return send(res, 200, 'image/png', fs.readFileSync(path.join(DIR, 'ic', path.basename(decodeURIComponent(u.pathname.slice(4)))))); }
    catch (e) { return send(res, 404, 'text/plain', ''); }
  }
  if (!authed) {
    const loginPath = (u.pathname === '/' || u.pathname === '/editor' || u.pathname === '/editor.html');
    // a wrong/expired password carried in the URL -> redirect straight to the clean login ('/'),
    // so the bad ?pw=... never lingers in the address bar (and is not echoed back in the page).
    if (loginPath && u.searchParams.has('pw')) {
      res.writeHead(302, { location: '/', 'cache-control': 'no-store' });
      return res.end();
    }
    // bare URL: show a form to enter the one-time password instead of a dead 401
    if (loginPath) {
      return send(res, 200, 'text/html; charset=utf-8',
        '<!doctype html><meta name=viewport content="width=device-width,initial-scale=1">'+
        '<body style="margin:0;height:100vh;display:grid;place-items:center;background:#0a0f1a;color:#eef3fb;font-family:-apple-system,Segoe UI,Roboto,Arial">'+
        '<form onsubmit="location=\'/?pw=\'+encodeURIComponent(p.value.toUpperCase());return false" style="text-align:center">'+
        '<h2>Home editor</h2><p style="color:#8fa0b8">Enter the one-time password shown on the TV</p>'+
        '<input id=p autofocus inputmode=latin autocapitalize=characters maxlength=6 value="" '+
          'oninput="this.value=this.value.toUpperCase().replace(/[^A-Z0-9]/g,\'\');if(this.value.length===6)this.form.requestSubmit?this.form.requestSubmit():this.form.submit()" '+
          'style="font-size:30px;letter-spacing:8px;text-align:center;text-transform:uppercase;width:210px;padding:10px;border-radius:10px;border:1px solid #334;background:#070b12;color:#fff">'+
        '<br><button style="margin-top:16px;font-size:18px;padding:10px 22px;border:0;border-radius:10px;background:#5ea0ff;color:#06101f;font-weight:700">Open</button></form>');
    }
    return send(res, 401, 'text/plain', 'unauthorized');
  }

  if (u.pathname === '/' || u.pathname === '/editor' || u.pathname === '/editor.html') {
    try { return send(res, 200, 'text/html; charset=utf-8', fs.readFileSync(path.join(DIR, 'editor.html'))); }
    catch (e) { return send(res, 500, 'text/plain', 'editor.html missing'); }
  }
  if (u.pathname === '/api/apps') {
    const r = luna('luna://com.webos.applicationManager/listLaunchPoints', {});
    const apps = (r.launchPoints || []).filter(p => p.id.indexOf(APP_BASE) !== 0).map(p => ({ id: p.id, title: p.title }));
    return send(res, 200, 'application/json', JSON.stringify(apps));
  }
  if (u.pathname === '/api/config') {
    let c = null; try { c = fs.readFileSync(HOME, 'utf8'); } catch (e) {}
    if (c) return send(res, 200, 'application/json', c);     // saved layout wins
    // no saved layout yet: build the CURRENT state (so the editor opens matching the home)
    let binds = {}; try { binds = JSON.parse(fs.readFileSync(KB, 'utf8')); } catch (e) {}
    const btn = [ {code:1037,button:'Netflix',icon:'NETFLIX',color:'#e50914'},
                  {code:1042,button:'Disney+',icon:'Disney+',color:'#0e3a8a'},
                  {code:1038,button:'Prime Video',icon:'prime video',color:'#00a8e1'},
                  {code:1044,button:'Rakuten TV',icon:'Rakuten TV',color:'#bf0066'} ];
    const quickAccess = btn.map(b => ({ ...b, target: (binds[b.code] && binds[b.code].id) || null }));
    const bound = new Set(quickAccess.map(q => q.target).filter(Boolean));
    const r = luna('luna://com.webos.applicationManager/listLaunchPoints', {});
    const items = (r.launchPoints || [])
      .filter(p => p.id.indexOf(APP_BASE) !== 0 && !bound.has(p.id))
      .sort((a,b)=>(a.title||a.id).localeCompare(b.title||b.id))
      .map(p => ({ type:'app', id:p.id }));
    const cfg = { wallpaper:{type:'dynamic'}, clock:{show:true,withDate:false,style:'engraved'},
      folderStyle:'geo', quickAccess, items, hidden:[], inputs:['HDMI_1','HDMI_2','HDMI_3','TV'] };
    return send(res, 200, 'application/json', JSON.stringify(cfg));
  }
  // remote-key capture relay: the phone can't read the TV remote, so the launcher (on the TV)
  // reports the next key it receives here while the popup is open.
  if (u.pathname === '/api/capture/arm')    { capture = { armed:true, code:null }; return send(res,200,'application/json','{"ok":true}'); }
  if (u.pathname === '/api/capture/cancel') { capture = { armed:false, code:null }; return send(res,200,'application/json','{"ok":true}'); }
  if (u.pathname === '/api/ping')           { return send(res,200,'application/json','{"ok":true}'); }
  if (u.pathname === '/api/capture/state')  { return send(res,200,'application/json', JSON.stringify({ ...capture, rev: saveRev })); }
  if (u.pathname === '/api/capture/report') { capture.code = parseInt(u.searchParams.get('code'),10)||null; capture.armed = false; return send(res,200,'application/json','{"ok":true}'); }
  if (u.pathname === '/api/save' && req.method === 'POST') {
    let b = ''; req.on('data', d => b += d); req.on('end', () => {
      try {
        const cfg = JSON.parse(b);
        const kb = cfg._keybinds; delete cfg._keybinds;              // remote-key map goes to Input Hook
        try { fs.mkdirSync(path.dirname(HOME), { recursive: true }); } catch (e) {}
        fs.writeFileSync(HOME, JSON.stringify(cfg, null, 2));
        saveRev++;                                                   // signal the launcher to repaint
        if (kb && typeof kb === 'object') {                          // MERGE, so the Home (773) binding survives
          let cur = {}; try { cur = JSON.parse(fs.readFileSync(KB, 'utf8')); } catch (e) {}
          Object.assign(cur, kb);
          fs.writeFileSync(KB, JSON.stringify(cur));
        }
        return send(res, 200, 'text/plain', 'ok');
      } catch (e) { return send(res, 400, 'text/plain', 'bad json'); }
    });
    return;
  }
  send(res, 404, 'text/plain', '');
}).listen(PORT, '0.0.0.0', () => console.log('editor server up on ' + PORT));  // IPv4, reachable on the LAN
