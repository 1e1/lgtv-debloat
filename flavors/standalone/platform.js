// Platform layer — STANDALONE flavor.
//
// The core (launcher/index.html) never talks to the TV's privileged services itself: it calls
// PLATFORM, and each flavor provides that object. This one relies on the Homebrew Channel root
// service (../shared/hbc.js, inlined before this file) for everything webOS refuses to a Dev Mode
// app, and leaves the Home button to an LG Input Hook keybind (773 -> this app).
const PLATFORM={
  name:'standalone',
  // every launch point, as {id:{title,icon}} — webOS 6+ answers "Denied method call" to a Dev Mode app
  async listApps(){
    let r=await lunaRoot('luna://com.webos.applicationManager/listLaunchPoints',{});
    if(!r||!r.launchPoints){try{const d=await luna('luna://com.webos.applicationManager/listLaunchPoints',{});if(d&&d.launchPoints)r=d;}catch(e){}}   // older webOS: allowed directly
    const o={};(r&&r.launchPoints||[]).forEach(p=>{o[p.id]={title:p.title,icon:p.icon};});return o;},
  // friendly names of the external inputs, as {HDMI_2:"Soundbar"}
  async inputLabels(){const o={};try{const r=await lunaRoot('luna://com.webos.service.eim/getAllInputStatus',{});(r.devices||[]).forEach(d=>{if(d&&d.id)o[d.id]=d.label;});}catch(e){}return o;},
  // where an app's icon can be loaded from. The sandbox cannot read file:// outside the app's own
  // folder, so syncIcons() copies the icons into ic/ first.
  iconUrl:id=>'ic/'+id+'.png',
  async syncIcons(){try{await hbcExec("sh '"+APPDIR+"/sync-icons.sh'");}catch(e){}},
  tvAddress:ROOT.tvAddress,readLayout:ROOT.readLayout,readKeyBinds:ROOT.readKeyBinds,
  startEditor:ROOT.startEditor,stopEditor:ROOT.stopEditor,launchFallback:ROOT.launchFallback,warm:ROOT.warm
};
