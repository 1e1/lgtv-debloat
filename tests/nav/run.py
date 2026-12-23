#!/usr/bin/env python3
"""Navigation bench: runs the staged launcher in a headless Chromium, off the TV.

    usage: tests/nav/run.py <stage-dir>          (a built app directory, see `make stage`)

The launcher is loaded in a 1920x1080 iframe (so the layout does not depend on the browser's own
window chrome), with a fake luna bridge standing in for the TV: the Homebrew Channel root service,
the application manager, the files the launcher reads and — for a flavor that goes through it —
Home Chooser's launcher service, answering in the shapes of its API description (level 3). A driver presses keys and records where
the focus goes; its verdicts come back through postMessage and are read from the dumped DOM.

Fixtures are neutral on purpose: LG's stock apps plus made-up `org.example.*` ones.
Needs a Chromium-family browser: set CHROME, or have one of the usual names installed.
"""
import html, json, os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))

def find_browser():
    cands = [os.environ.get('CHROME'), '/Applications/Chromium.app/Contents/MacOS/Chromium',
             '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
             'google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser']
    for c in cands:
        if not c: continue
        p = c if os.path.isabs(c) else shutil.which(c)
        if p and os.path.exists(p): return p
    sys.exit('no Chromium-family browser found: set CHROME=/path/to/browser')

# ---- fixtures -------------------------------------------------------------------------------
STOCK = [('amazon.alexa.view', 'Amazon Alexa'), ('com.webos.app.discovery', 'Apps'),
         ('com.webos.app.homeconnect', 'Home Dashboard'), ('org.webosbrew.hbchannel', 'Homebrew Channel'),
         ('com.webos.app.lgchannels', 'LG Channels'), ('org.webosbrew.inputhook', 'LG Input Hook'),
         ('com.webos.app.mediadiscovery', 'Media Player'), ('com.webos.app.sportsteamsettings', 'Sports Alert'),
         ('com.webos.app.browser', 'Web Browser')]
EXTRA = [('org.example.video', 'Video'), ('org.example.music', 'Music'), ('org.example.news', 'News'),
         ('org.example.kids', 'Kids'), ('org.example.radio', 'Radio'), ('org.example.photos', 'Photos')]
KEYS = [(1037, 'Netflix', 'NETFLIX', '#e50914'), (1042, 'Disney+', 'Disney+', '#0e3a8a'),
        (1038, 'Prime Video', 'prime video', '#00a8e1'), (1044, 'Rakuten TV', 'Rakuten', '#bf0066')]  # 'Rakuten': a stale saved label

def lp(pairs): return [dict(id=i, title=t) for i, t in pairs]
def home(targets):
    return dict(wallpaper=dict(type='dynamic'), clock=dict(show=True, withDate=False, style='engraved'),
                quickAccess=[dict(code=c, button=b, icon=i, color=col, target=t) for (c, b, i, col), t in zip(KEYS, targets)],
                items=[dict(type='app', id='org.example.radio'), dict(type='app', id='org.example.photos'),
                       dict(type='app', id='com.webos.app.lgchannels'), dict(type='app', id='com.webos.app.browser'),
                       dict(type='folder', name='Tools', icon='tools', tint='#495057',
                            apps=['com.webos.app.discovery', 'org.webosbrew.hbchannel', 'org.webosbrew.inputhook']),
                       dict(type='app', id='amazon.alexa.view')],
                hidden=['com.webos.app.sportsteamsettings', 'com.webos.app.mediadiscovery', 'com.webos.app.homeconnect'],
                inputs=['HDMI_1', 'HDMI_2', 'HDMI_3', 'TV'])

A1, A2, A3, A4, FOLD, A6 = 'app:org.example.radio', 'app:org.example.photos', 'app:com.webos.app.lgchannels', 'app:com.webos.app.browser', 'folder:4', 'app:amazon.alexa.view'
S1, S2, S3, S4 = 'app:org.example.video', 'app:org.example.music', 'app:org.example.news', 'app:org.example.kids'
I1, I2, I3, TV = 'input:HDMI_1', 'input:HDMI_2', 'input:HDMI_3', 'input:TV'
HBC, IH, SPORT, BRW, AL = 'app:org.webosbrew.hbchannel', 'app:org.webosbrew.inputhook', 'app:com.webos.app.sportsteamsettings', 'app:com.webos.app.browser', 'app:amazon.alexa.view'

def scenarios(self_id, flavor):
    me = [(self_id, 'Home')]
    sc = {
     # a layout saved from the editor: 6 center items (one folder), the 4 remote keys assigned
     'configured': dict(lp=lp(STOCK + EXTRA + me), home=home(['org.example.video', 'org.example.music', 'org.example.news', 'org.example.kids']), binds={}, tests=[
      ['inputs: up jumps to the leftmost', I3, ['Up'], [I1]],
      ['inputs: right, then out to Guide', I3, ['Right', 'Right'], [TV, 'm:guide']],
      ['inputs: left edge stays', I1, ['Left'], [I1]],
      ['inputs: down -> nearest center app (from HDMI 1)', I1, ['Down'], [A1]],
      ['inputs: down -> nearest center app (from TV)', TV, ['Down'], [A1]],
      ['menu: up jumps to the rightmost', 'm:search', ['Up'], ['m:account']],
      ['menu: left, then out to TV/Antenna', 'm:search', ['Left', 'Left'], ['m:guide', TV]],
      ['menu: right edge stays', 'm:account', ['Right'], ['m:account']],
      ['menu: down from Guide -> nearest center app', 'm:guide', ['Down'], [A3]],
      ['menu: down from Search -> nearest center app', 'm:search', ['Down'], [A3]],
      ['menu: down from Settings -> nearest center app', 'm:settings', ['Down'], [A3]],
      ['menu: down from Customize -> first special key', 'm:server', ['Down'], [S1]],
      ['menu: down from Notifications -> first special key', 'm:notif', ['Down'], [S1]],
      ['menu: down from Account -> first special key', 'm:account', ['Down'], [S1]],
      ['special: left -> nearest center app (1st)', S1, ['Left'], [A3]],
      ['special: left -> nearest center app (2nd)', S2, ['Left'], [A3]],
      ['special: left -> nearest center app (3rd)', S3, ['Left'], [A6]],
      ['special: left -> nearest center app (4th)', S4, ['Left'], [A6]],
      ['special: down walks, bottom stays', S1, ['Down', 'Down', 'Down', 'Down'], [S2, S3, S4, S4]],
      ['special: up from the top one -> Account', S1, ['Up'], ['m:account']],
      ['special: up walks', S4, ['Up', 'Up'], [S3, S2]],
      ['special: right has no effect', S3, ['Right'], [S3]],
      ['center: normal moves inside', A1, ['Right', 'Right', 'Down', 'Left', 'Left'], [A2, A3, A6, FOLD, A4]],
      ['center: right edge -> nearest special key (row 1)', A3, ['Right'], [S2]],
      ['center: right edge -> nearest special key (row 2)', A6, ['Right'], [S4]],
      ['center: up from top row -> nearest top button (left)', A1, ['Up'], [TV]],
      ['center: up from top row -> nearest top button (middle)', A2, ['Up'], [TV]],
      ['center: up from top row -> nearest top button (right)', A3, ['Up'], ['m:guide']],
      ['center: left and bottom edges stay', A4, ['Left', 'Down'], [A4, A4]],
     ], ring=FOLD, keep=['m:search', 'input:HDMI_2', S3, FOLD, A6], gone=A2,
        pills=['NETFLIX', 'Disney+', 'prime video', 'Rakuten TV'], launchTest=A1, selfId=self_id, coach=False, defaultFocus=A3),
     # first run: nothing saved, only the stock apps, Input Hook only binds Home
     'fresh': dict(lp=lp(STOCK + me), home=None, binds={'773': {'action': 'launch', 'id': self_id}}, tests=[
      ['no special key: Customize down -> nearest center app', 'm:server', ['Down'], [HBC]],
      ['no special key: Account down -> nearest center app', 'm:account', ['Down'], [HBC]],
      ['no special key: right edge stays (row 1)', HBC, ['Right'], [HBC]],
      ['no special key: right edge stays (row 2)', SPORT, ['Right'], [SPORT]],
      ['short last row: right is a normal move inside', BRW, ['Right'], [IH]],
      ['inputs: down -> nearest center app', I1, ['Down'], [AL]],
      ['center: up -> nearest top button (left)', AL, ['Up'], [TV]],
      ['center: up -> nearest top button (right)', HBC, ['Up'], ['m:guide']],
     ], ring=None, selfId=self_id, coach=True, defaultFocus=HBC),
     # 2 of the 4 remote keys assigned, and the direct launch call refused by the TV
     'partial': dict(lp=lp(STOCK + EXTRA + me), home=home([None, 'org.example.video', None, 'org.example.kids']), binds={}, tests=[
      ['2 of 4 assigned: Account down -> first available', 'm:account', ['Down'], [S1]],
      ['2 of 4 assigned: up from first available -> Account', S1, ['Up'], ['m:account']],
      ['2 of 4 assigned: down skips the empty slot, bottom stays', S1, ['Down', 'Down'], [S4, S4]],
      ['2 of 4 assigned: center right -> nearest available (row 1)', A3, ['Right'], [S1]],
      ['2 of 4 assigned: center right -> nearest available (row 2)', A6, ['Right'], [S4]],
     ], ring=None, launchTest=A1, denyDirect=True, selfId=self_id, coach=False, defaultFocus=A3),
    }
    for m in sc.values(): m['flavor'] = flavor
    if flavor == 'legacy':
        sc['fresh']['hc'] = 'not-home'   # installed and allowed, not chosen as Home yet: works, says nothing
        for name, state, text, what in [
            ('hc-absent', 'absent', 'Home Chooser', 'Home Chooser missing: said in plain words'),
            ('hc-setup', 'before-elevation', 'Open Home Chooser', 'Home Chooser not set up yet: the owner is told to open it once'),
            ('hc-denied', 'not-permitted', 'Reinstall', 'permission not granted at install: the owner is told to reinstall')]:
            sc[name] = dict(lp=lp(STOCK + me), home=None, binds={}, tests=[], selfId=self_id, flavor=flavor,
                            hc=state, notice=text, noticeName=what, noticeOnly=True)
    return sc

# ---- what stands in for the TV ----------------------------------------------------------------
MOCK = '''<style>*{transition:none!important}</style><!-- transitions do not advance under headless virtual time: computed styles would be read mid-way -->
<script>
window.__M__=%s;window.__calls=[];window.__cmds=[];window.__hc=[];window.__iconBatches=[];
window.__PNG='data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
// a property of window, as on the TV (a bare class declaration would not be one)
window.PalmServiceBridge=class PalmServiceBridge{cancel(){}
 call(uri,params){const p=JSON.parse(params||'{}'),M=window.__M__;let out={returnValue:true};
 if(uri.indexOf('applicationManager/launch')>=0){window.__calls.push('direct:'+p.id);out=M.denyDirect?{returnValue:false,errorText:'Denied method call'}:{returnValue:true};}
 else if(uri.indexOf('applicationManager/listLaunchPoints')>=0)out={returnValue:false,errorText:'Denied method call "listLaunchPoints" for category "/"'};
 if(uri.indexOf('hbchannel.service/exec')>=0){const c=p.command||'';let s='';
  if(c.indexOf('applicationManager/launch')>=0)window.__calls.push('root-launch');
  window.__cmds.push(c);
  if(c.indexOf('listLaunchPoints')>=0)s=JSON.stringify({returnValue:true,launchPoints:M.lp});
  else if(c.indexOf('lghome/home.json')>=0)s=M.home?JSON.stringify(M.home):'';
  else if(c.indexOf('keybinds.json')>=0)s=JSON.stringify(M.binds||{});
  else if(c.indexOf('ip route')>=0)s='192.168.1.23\\n';
  else if(c.indexOf('getAllInputStatus')>=0)s=JSON.stringify({devices:[]});
  else if(c.trim()===':')window.__warm=(window.__warm||0)+1;
  out={returnValue:true,stdoutString:s};}
 if(uri.indexOf('homechooser.service/')>=0){const m=uri.split('/').pop(),hc=M.hc||'ok',ok={returnValue:true,apiVersion:3};window.__hc.push(m);
  const refuse=(code)=>({returnValue:false,apiVersion:3,errorCode:code,errorText:code});
  if(hc==='absent')out={returnValue:false,errorCode:-1,errorText:'Service does not exist: org.webosbrew.homechooser.service.'};   // the bus answers, not Home Chooser
  else if(m==='getInfo')out=Object.assign({version:'0.3.0',root:hc!=='before-elevation',permission:'org.webosbrew.homechooser.applications',permitted:hc!=='not-permitted',isSelectedHome:hc!=='not-home'},ok);
  else if(hc==='before-elevation')out=refuse('notRoot');
  else if(hc==='not-permitted')out=refuse('noPermission');
  else if(m==='listLaunchPoints')out=Object.assign({launchPoints:M.lp.map(a=>({launchPointId:a.id+'_default',id:a.id,title:a.title,lptype:'default',icon:'/usr/palm/applications/'+a.id+'/icon.png'}))},ok);
  else if(m==='listInputs')out=Object.assign({inputs:[{id:'com.webos.app.hdmi2',inputId:'HDMI_2',label:'Soundbar',port:2,connected:true,params:{}}]},ok);
  else if(m==='getIcons'){window.__iconBatches.push(p.items.length);   // every third app has no icon; a reply never carries more than 5 (stands for the 1 MiB budget)
   out=Object.assign({icons:p.items.map((it,i)=>M.lp.findIndex(a=>a.id===it.id)%%3===2?{errorCode:'noIcon',errorText:'no icon'}:i>=5?{errorCode:'overBudget',errorText:'ask again'}:{mimeType:'image/png',dataUrl:window.__PNG,byteLength:68})},ok);}
  else out=refuse('badRequest');}
 setTimeout(()=>this.onservicecallback&&this.onservicecallback(JSON.stringify(out)),10);}}
</script>
'''
DRIVER = '''<script>
setTimeout(async()=>{const M=window.__M__,out=[];
 const q=a=>document.querySelector('[data-act="'+a+'"]');
 const key=k=>document.dispatchEvent(new KeyboardEvent('keydown',{key:k,bubbles:true}));
 const push=(name,ok,got,expect)=>out.push({name,ok:!!ok,got,expect});
 try{
  push('layout: the bench viewport is 1920x1080',innerWidth===1920&&innerHeight===1080,[innerWidth,innerHeight],[1920,1080]);
  {const n=document.getElementById('notice'),shown=!!n&&n.classList.contains('on'),txt=n?n.textContent:'';
   if(M.notice)push('notice: '+M.noticeName,shown&&txt.indexOf(M.notice)>=0,[shown,txt],[true,'… '+M.notice+' …']);
   else push('notice: nothing is shown when the platform has nothing to say',!shown,[shown,txt],[false,'']);
   if(M.noticeOnly){push('degraded: the screen is still there (menu and inputs), nothing thrown',!!q('m:server')&&!!q('input:TV')&&!/^ERR/.test(document.getElementById('clock').textContent),document.getElementById('clock').textContent,'menu, inputs, a clock');
    parent.postMessage({navout:out},'*');return;}}
  if(M.flavor==='legacy'){const hc=window.__hc,cmds=window.__cmds,ic=JSON.parse(localStorage.getItem('lghome_icons')||'{}'),n=Object.keys(ic).length;
   push('legacy: getInfo is asked first, then the app list comes from Home Chooser',hc[0]==='getInfo'&&hc.indexOf('listLaunchPoints')>0,hc.slice(0,3),['getInfo','listLaunchPoints','…']);
   push('legacy: the root service is never asked for the app list, the input names or the icons',!cmds.some(c=>/listLaunchPoints|getAllInputStatus|sync-icons/.test(c)),cmds.filter(c=>/listLaunchPoints|getAllInputStatus|sync-icons/.test(c)),[]);
   push('legacy: input names come from Home Chooser',INPUT_LABEL.HDMI_2==='Soundbar',INPUT_LABEL.HDMI_2,'Soundbar');
   const want=M.lp.filter((a,i)=>i%3!==2).length;
   push('legacy: icons are read through Home Chooser, 64 at most per call, asked again when the reply was full, and cached',n===want&&window.__iconBatches.every(b=>b<=64)&&window.__iconBatches.length>1&&Object.keys(ic).every(k=>String(ic[k][1]).indexOf('data:image/')===0),[n,window.__iconBatches],[want,'several calls of 64 at most']);
   push('legacy: a cached icon is on screen, an app without icon keeps its letter',!!document.querySelector('img.ai[src^="data:image/"]')&&!!document.querySelector('span.lg[data-id]'),[!!document.querySelector('img.ai[src^="data:image/"]'),!!document.querySelector('span.lg[data-id]')],[true,true]);
   const before=window.__iconBatches.length;await PLATFORM.syncIcons();
   push('legacy: icons already cached are not asked again',window.__iconBatches.length===before||window.__iconBatches.slice(before).every(b=>b<=M.lp.length-want),window.__iconBatches.slice(before),'only the apps without icon, or nothing');}
  else push('standalone: Home Chooser is never called',window.__hc.length===0,window.__hc,[]);
  push('the launcher never lists itself',!document.querySelector('[data-act="app:'+M.selfId+'"]'),'listed? '+!!document.querySelector('[data-act="app:'+M.selfId+'"]'),'not listed');
  // the bench starts with an empty cache, like a first launch: the first paint has no app yet
  push('cold start: once the apps arrive, the focus is on the top-right tile of the center grid',cur&&cur.dataset.act===M.defaultFocus,cur&&cur.dataset.act,M.defaultFocus);
  push('first-run coach mark is '+(M.coach?'shown':'hidden'),document.getElementById('coach').classList.contains('on')===M.coach,document.getElementById('coach').className,M.coach);
  for(const [name,start,keys,expect] of M.tests){const el=q(start);
   if(!el){push(name,false,'start not found: '+start,expect);continue;}
   setFocus(el);const got=[];for(const k of keys){key('Arrow'+k);got.push(cur.dataset.act);}
   push(name,JSON.stringify(got)===JSON.stringify(expect),got,expect);}
  for(const a of (M.keep||[])){const el=q(a);if(!el){push('a late repaint keeps the focus on '+a,false,'start not found');continue;}
   setFocus(el,true);render();   // the user moved there; then a late background refresh repaints (config, input names, icons)
   push('a late repaint keeps the focus on '+a,cur.isConnected&&cur.dataset.act===a&&cur.classList.contains('focus')&&document.querySelectorAll('.focus').length===1,cur.dataset.act,a);}
  if(M.ring){setFocus(q(M.ring));key('Enter');
   key('ArrowRight');const sel=document.querySelector('.ritem.sel');
   push('ring: the highlighted item is the destination of the rotation',sel===ring.items[1],ring.items.indexOf(sel),1);
   ring.rot=ring.target;layoutRing();key('Enter');                                        // OK on the item at the top
   const el=ring.items[1],p=document.createElement('div');p.style.cssText='position:absolute;transform:'+el.style.transform;document.body.appendChild(p);
   const got=getComputedStyle(el).transform,want=getComputedStyle(p).transform;
   push('ring: the validated item stays where it is',got===want,got,want);
   const g=[ringProgress(-20),ringProgress(0),ringProgress(45),ringProgress(140),ringProgress(280),ringProgress(9999)].map(v=>+v.toFixed(3));
   push('ring: the rotation curve starts at once (30% done after 45 ms), never goes backwards, is over in 280 ms',g[0]===0&&g[1]===0&&g[2]>=0.3&&g[3]>g[2]&&g[4]===1&&g[5]===1,g,'[0,0,>=0.3,more,1,1]');
   key('ArrowUp');}
  if(M.launchTest){window.__calls.length=0;setFocus(q(M.launchTest));key('Enter');await new Promise(r=>setTimeout(r,150));
   const want=M.denyDirect?['direct:'+M.launchTest.slice(4),'root-launch']:['direct:'+M.launchTest.slice(4)];
   push(M.denyDirect?'launch: falls back to the root service when the direct call is refused':'launch: an app is launched directly, without waking the root service',JSON.stringify(window.__calls)===JSON.stringify(want),window.__calls.slice(),want);
   window.__warm=0;_hbcAt=0;setFocus(q('m:search'));   // _hbcAt=0: as after a long idle
   setFocus(q('m:server'));await new Promise(r=>setTimeout(r,50));
   push('customize: focusing the button wakes the root service ahead of the popup',window.__warm===1,window.__warm,1);}
  if(M.pills){const got=[...document.querySelectorAll('#shortcuts .keypill')].map(e=>e.textContent);
   push('known remote keys show their canonical label, whatever an older saved layout says',JSON.stringify(got)===JSON.stringify(M.pills),got,M.pills);}
  {const el=q(M.launchTest||M.defaultFocus),inp=q('input:HDMI_1');render();
   push('repaint: nothing changed, the very same tiles stay (no flicker)',q(M.launchTest||M.defaultFocus)===el&&el.isConnected,q(M.launchTest||M.defaultFocus)===el,true);
   INPUT_LABEL.HDMI_1='Console';if(typeof applyInputLabels==='function')applyInputLabels();
   push('repaint: an input name arriving late is applied in place',q('input:HDMI_1')===inp&&inp.dataset.label==='Console',[q('input:HDMI_1')===inp,inp.dataset.label],[true,'Console']);
   const before=document.querySelectorAll('#grid [data-nav]').length;if(typeof retryIcons==='function')retryIcons();
   push('repaint: icons arriving late are swapped in place',typeof retryIcons==='function'&&q(M.launchTest||M.defaultFocus)===el&&document.querySelectorAll('#grid [data-nav]').length===before&&!!document.querySelector('span.lg[data-id]'),[typeof retryIcons,q(M.launchTest||M.defaultFocus)===el],['function',true]);
   CFG.items=CFG.items.slice().reverse();render();const rebuilt=q(M.launchTest||M.defaultFocus)!==el;CFG.items=CFG.items.slice().reverse();render();
   push('repaint: a changed layout is rebuilt',rebuilt,rebuilt,true);}
  {window.__act=0;const PS=window.PalmSystem=window.PalmSystem||{};PS.activate=()=>{window.__act++;};
   document.dispatchEvent(new Event('webOSRelaunch'));
   push('relaunch: Home pressed while the page is still alive in the background brings it back to the front',window.__act===1,window.__act,1);
   delete PS.activate;}
  {let n=0;const real=Storage.prototype.setItem;Storage.prototype.setItem=function(){n++;return real.apply(this,arguments);};
   cacheSet('lghome_probe',{a:1});cacheSet('lghome_probe',{a:1});cacheSet('lghome_probe',{a:2});
   Storage.prototype.setItem=real;localStorage.removeItem('lghome_probe');
   push('storage: a value that has not changed is not written again',n===2,n,2);}
  {const bad=window.__cmds.filter(c=>/splash|capture/i.test(c));
   push('splash: only the packaged image — the launcher never photographs the screen nor rewrites its splash',bad.length===0&&typeof refreshSplash==='undefined'&&!PLATFORM.saveSplash,[bad.length,typeof refreshSplash,!!PLATFORM.saveSplash],[0,'undefined',false]);}
  if(M.gone){setFocus(q(M.gone),true);CFG.items=CFG.items.filter(i=>('app:'+i.id)!==M.gone);render();
   push('a repaint that removes the focused app falls back to a live tile',cur.isConnected&&cur.classList.contains('focus'),cur.dataset.act,'any live element');}
 }catch(e){push('driver error',false,String(e&&e.stack||e));}
 parent.postMessage({navout:out},'*');
},1500);
</script>
'''
HARNESS = '''<!doctype html><meta charset="utf-8"><body style="margin:0;background:#000">
<iframe src="index.html" width="1920" height="1080" style="border:0;display:block"></iframe>
<script>addEventListener('message',e=>{if(e.data&&e.data.navout){const p=document.createElement('pre');p.id='navout';p.textContent=JSON.stringify(e.data.navout);document.body.appendChild(p);}});</script>
'''

def run(browser, page, timeout=40):
    prof = tempfile.mkdtemp(prefix='navbench-'); out = os.path.join(prof, 'dom.html')
    with open(out, 'w') as f:
        p = subprocess.Popen([browser, '--headless=new', '--disable-gpu', '--no-first-run', '--no-sandbox',
                              '--allow-file-access-from-files', '--force-device-scale-factor=1',
                              '--user-data-dir=' + os.path.join(prof, 'profile'), '--window-size=2000,1300',
                              '--virtual-time-budget=6000', '--dump-dom', 'file://' + page],
                             stdout=f, stderr=subprocess.DEVNULL)
    t0 = time.time(); dom = ''
    while time.time() - t0 < timeout:
        time.sleep(0.5)
        dom = open(out).read()
        if 'id="navout"' in dom: break
    time.sleep(0.3); p.terminate()
    try: p.wait(3)
    except subprocess.TimeoutExpired: p.kill()
    shutil.rmtree(prof, ignore_errors=True)
    m = re.search(r'<pre id="navout">(.*?)</pre>', dom, re.S)
    return json.loads(html.unescape(m.group(1))) if m else None

def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    stage = os.path.abspath(sys.argv[1]); browser = find_browser()
    self_id = json.load(open(os.path.join(stage, 'appinfo.json')))['id']
    work = tempfile.mkdtemp(prefix='navbench-pages-'); failed = 0; total = 0
    idx = open(os.path.join(stage, 'index.html')).read()
    fl = re.search(r"const PLATFORM=\{\s*name:'(\w+)'", idx)
    if not fl: sys.exit('cannot tell the flavor: no PLATFORM={name:…} in the staged index.html')
    for name, m in scenarios(self_id, fl.group(1)).items():
        d = os.path.join(work, name); shutil.copytree(stage, d)
        p = os.path.join(d, 'index.html'); s = open(p).read()
        assert '<body>' in s and '</body>' in s
        s = s.replace('<body>', '<body>\n' + MOCK % json.dumps(m), 1).replace('</body>', DRIVER + '</body>', 1)
        open(p, 'w').write(s); open(os.path.join(d, 'harness.html'), 'w').write(HARNESS)
        res = run(browser, os.path.join(d, 'harness.html'))
        if res is None: print(f'{name:11s} NO RESULT (the page did not report)'); failed += 1; continue
        bad = [t for t in res if not t['ok']]; total += len(res); failed += len(bad)
        print(f'{name:11s} {len(res) - len(bad)}/{len(res)} pass')
        for t in bad: print('   FAIL', t['name'], '| got', t.get('got'), '| expected', t.get('expect'))
    shutil.rmtree(work, ignore_errors=True)
    print(f'navigation bench: {total - failed}/{total}' + ('' if not failed else '  — FAILED'))
    sys.exit(1 if failed else 0)

if __name__ == '__main__': main()
