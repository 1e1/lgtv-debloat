// Shared by the flavors — what goes through the Homebrew Channel root service.
//
// The root service sleeps: it exits after some 10-20 s without a request, and the next call then
// waits about 4 s for it to start (42 ms when awake). So nothing the user is waiting on may depend
// on it — launching does not (see `launch` in the core), and rootWarm() wakes it ahead of the editor.
let _hbcAt=0;   // when the root service was last called
function hbcExec(command){_hbcAt=Date.now();return luna('luna://org.webosbrew.hbchannel.service/exec',{command}).then(r=>r&&typeof r.stdoutString==='string'?r.stdoutString:'').catch(()=>'');}
async function lunaRoot(uri,params){const out=await hbcExec("luna-send -n 1 "+uri+" '"+JSON.stringify(params||{}).replace(/'/g,"'\\''")+"'");try{return JSON.parse(out);}catch(e){return {};}}
const APPDIR='/media/developer/apps/usr/palm/applications/__APP_ID__';
// What every flavor does the same way, because only root can: read the two files that live outside
// the app directory, and run the editor's short-lived server.
const ROOT={
  // the TV's address on the LAN (shown in the Customize popup), '' if unknown
  async tvAddress(){const out=await hbcExec("ip route get 1.1.1.1 2>/dev/null | grep -oE 'src [0-9.]+' | awk '{print $2}'");return (out||'').trim();},
  // the layout saved by the editor, or null. It lives outside the app directory, so a reinstall keeps it.
  async readLayout(){try{const c=JSON.parse(await hbcExec("cat /home/root/.config/lghome/home.json 2>/dev/null"));if(c&&c.inputs)return c;}catch(e){}return null;},
  // the remote-key map LG Input Hook applies, as {"1037":{"action":"launch","id":"…"}}
  async readKeyBinds(){try{return JSON.parse(await hbcExec("cat /home/root/.config/lginputhook/keybinds.json 2>/dev/null"))||{};}catch(e){return {};}},
  // the editor backend only lives while the Customize popup is open
  startEditor:pw=>hbcExec("sh "+APPDIR+"/start-editor.sh "+pw),
  stopEditor:()=>hbcExec("sh "+APPDIR+"/stop-editor.sh"),
  // used only if the direct launch call is refused
  launchFallback:id=>lunaRoot('luna://com.webos.applicationManager/launch',{id}),
  // wake the root service if it has probably gone to sleep
  warm(){if(Date.now()-_hbcAt>8000)hbcExec(':');}
};
