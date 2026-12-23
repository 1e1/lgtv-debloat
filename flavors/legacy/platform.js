// Platform layer — LEGACY flavor: the Home button belongs to Home Chooser.
//
// The app list, the input names and the icons come from Home Chooser's launcher API, through its
// own client (../vendor/homechooser.js, inlined before this file): no root of our own for what the
// owner sees. This launcher intercepts no key and redirects nothing: being the Home app, and
// staying it across boots, is Home Chooser's job.
// Only the editor still needs root (a file outside the app directory, a short-lived server): that
// part is the same as in the standalone flavor (../shared/hbc.js). Without the root service the
// launcher still shows the apps; it just cannot be customized from a phone.
const HC_SETUP='Open Home Chooser once to finish its setup, then come back.';
const HC_REINSTALL='Reinstall this launcher: its permission was not granted (Home Chooser must be opened once first).';
const HC_ABSENT='Home Chooser is not installed or too old: the app list cannot be refreshed.';
let _hcNotice='';                 // what the owner must do before the list can be read, '' when all is well
let _hcInfo=null;                 // one getInfo per start
let _hcApps={};                   // id -> icon path, as last listed: tells when a cached icon is stale
const ICON_KEY='lghome_icons';    // {id:[icon path, data URL]} — Home Chooser keeps nothing, the cache is ours
let ICONS={};try{ICONS=JSON.parse(localStorage.getItem(ICON_KEY)||'{}')||{};}catch(e){}
// Where this launcher stands with Home Chooser. Never rejects: resolves to true when the API can be used.
function hcReady(){
  if(!_hcInfo)_hcInfo=HomeChooser.getInfo().then(i=>{
    _hcNotice=!i.root?HC_SETUP:!i.permitted?HC_REINSTALL:'';   // not being the selected Home is fine: it still lists
    return !_hcNotice;
  },()=>{_hcNotice=HC_ABSENT;return false;});
  return _hcInfo;}

const PLATFORM={
  name:'legacy',
  // every launch point, in LG's order, as {id:{title,icon}}
  async listApps(){const o={};
    try{if(await hcReady()){const r=await HomeChooser.listLaunchPoints({});
      (r.launchPoints||[]).forEach(p=>{if(p.id&&!o[p.id])o[p.id]={title:p.title,icon:p.icon};});
      _hcApps={};Object.keys(o).forEach(id=>{_hcApps[id]=o[id].icon||'';});}}catch(e){}
    return o;},
  // friendly names of the external inputs, as {HDMI_2:"Soundbar"}
  async inputLabels(){const o={};
    try{if(await hcReady()){const r=await HomeChooser.listInputs({});(r.inputs||[]).forEach(i=>{if(i.inputId&&i.label)o[i.inputId]=i.label;});}}catch(e){}
    return o;},
  // an icon is a data URL read through Home Chooser; until it is cached, a path that does not load
  // (the core then shows the app's initial)
  iconUrl:id=>(ICONS[id]&&ICONS[id][1])||('ic/'+id+'.png'),
  // read what is missing or stale: 64 items at most per call, and again for what a full reply left out
  async syncIcons(){
    try{if(!(await hcReady()))return;
      let todo=Object.keys(_hcApps).filter(id=>!ICONS[id]||ICONS[id][0]!==_hcApps[id]),changed=false;
      Object.keys(ICONS).forEach(id=>{if(!(id in _hcApps)){delete ICONS[id];changed=true;}});   // uninstalled apps
      for(let guard=0;todo.length&&guard<20;guard++){
        const batch=todo.slice(0,64),r=await HomeChooser.getIcons({items:batch.map(id=>({id,size:'icon'}))});
        const again=[];let got=0;
        (r.icons||[]).forEach((ic,i)=>{const id=batch[i];
          if(ic&&ic.dataUrl){ICONS[id]=[_hcApps[id],ic.dataUrl];got++;changed=true;}
          else if(ic&&ic.errorCode==='overBudget')again.push(id);});
        todo=again.concat(todo.slice(64));
        if(!got&&again.length)break;          // a full reply that carried nothing: do not loop on it
      }
      if(changed){try{localStorage.setItem(ICON_KEY,JSON.stringify(ICONS));}catch(e){}}
    }catch(e){}},
  // what the owner must do about Home Chooser, '' when nothing
  async notice(){await hcReady();return _hcNotice;},
  tvAddress:ROOT.tvAddress,readLayout:ROOT.readLayout,readKeyBinds:ROOT.readKeyBinds,
  startEditor:ROOT.startEditor,stopEditor:ROOT.stopEditor,launchFallback:ROOT.launchFallback,warm:ROOT.warm
};
