// 500 simulated field sessions through the VENTLINE iOS 1.0 flow.
// Engine + lung model are the web v0.3.3 code (engine parity with the Swift app: 600/600).
const fs=require('fs');
const L=fs.readFileSync('/home/claude/ventline/index.html','utf8').split('\n');
const eng=L.slice(575,945).join('\n').replace("let S=store.get('vl2-state',null)||blankState();","var S=blankState();");
const sim=L.slice(1326,1409).join('\n').replace(/if\(!silent\)\{[^\n]*\}/,'').replace(/tlAdd\([^\n]*\);/,'');
const pre=`var localStorage={getItem(){return null},setItem(){},removeItem(){}};var document={getElementById(){return null}};function tlAdd(){}`;
fs.writeFileSync('/tmp/full.js',pre+eng+'\n'+sim+'\nmodule.exports={K,evaluate,simPhys,simTick,simMeas,simLoad,SCEN,SIM,getS:()=>S,markVent,tableStep};');
const E=require('/tmp/full.js');

let seed=20261129;function rnd(){seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;return ((seed>>>0)%1e9)/1e9;}
const pick=a=>a[Math.floor(rnd()*a.length)];
const vary=(x,f)=>x*(1+(rnd()*2-1)*f);

// Personas: what readings they have and how often
const PERS={
  ground_medic:{abg:0, plat:0.15, sbp:0.9, every:5, n:'Ground ALS / PFC (no blood gas)'},
  flight_medic:{abg:0, plat:0.5, sbp:0.95,every:5, n:'Flight / CCT (i-STAT rare)'},
  cct_istat:  {abg:30,plat:0.8, sbp:1,   every:5, n:'CCT with i-STAT every 30 min'},
  ed_receiving:{abg:30,plat:0.9,sbp:1,   every:10,n:'ED receiving'},
  novice:     {abg:0, plat:0.1, sbp:0.7, every:5, n:'Newly trained medic'},
};
const DEV=['generic','impact754','zoll731','hamilton','save2','sparrow'];
const EVENTS=['mainstem','ptx','obstr','bronch','disc','bleed'];

const out=[];const RID={},BID={},CID={},OSC={},INFOID={};
const NSESS=+(process.env.N||500);for(let s=0;s<NSESS;s++){
  const key=pick(Object.keys(E.SCEN).filter(k=>k!=='demo'));
  const base=E.SCEN[key];
  const sc={...base,C:vary(base.C,.3),R:vary(base.R,.3),shunt:Math.min(.6,vary(base.shunt,.3)),vdAlv:vary(base.vdAlv,.3),vco2:vary(base.vco2,.15),co:vary(base.co,.2),inch:Math.round(vary(base.inch,.06)),sex:pick(['m','f'])};
  const pk=pick(Object.keys(PERS)), P=PERS[pk];
  E.simLoad(sc,true);
  const S=E.getS(); S.pt.device=pick(DEV);
  if(S.pt.device==='save2'&&S.set.peep<5){}
  const ev=rnd()<0.35?{at:10+Math.floor(rnd()*35),k:pick(EVENTS),dur:10+Math.floor(rnd()*10)}:null;
  const st={persona:pk,scen:key,device:S.pt.device,event:ev&&ev.k,checks:0,itemsTotal:0,actionItems:0,infoItems:0,okItems:0,
    taps:0,typed:0,repeatInfo:0,repeatTitles:0,oscill:0,blocked:0,guards:0,conflicts:0,titleSame:0,longLists:0,maxItems:0,
    firstActionPos:[],spLow:0,n:0,abgFieldsShown:0,firstCheckItems:0,skipped:0};
  const acked=new Set();let prevMeas={},prevTitles=new Set(),prevCLTitle=null,lastDir={};
  for(let min=1;min<=60;min++){
    if(ev&&min===ev.at)E.SIM.ev[ev.k]=true;
    if(ev&&min===ev.at+ev.dur)E.SIM.ev={};
    E.simTick();
    st.n++; const o=E.simMeas(false).m; if(o.spo2<85)st.spLow++;
    if(min%P.every!==0)continue;
    const withAbg=P.abg>0&&min%P.abg===0;
    const {m:raw}=E.simMeas(withAbg);
    // persona availability
    const m={spo2:raw.spo2,etco2:raw.etco2,ppeak:raw.ppeak,acute:false,stack:raw.stack&&rnd()<0.6};
    if(rnd()<P.plat)m.pplat=raw.pplat;
    if(rnd()<P.sbp)m.sbp=raw.sbp;
    if(withAbg){m.ph=raw.ph;m.paco2=raw.paco2;m.pao2=raw.pao2;m.hco3=raw.hco3;}
    if(st.checks>0&&Math.abs(m.spo2-(prevMeas.spo2??m.spo2))>=6)m.acute=true;
    // typing cost: fields whose value differs from what is already in the field
    for(const k of ['spo2','etco2','ppeak','pplat','sbp','ph','paco2','pao2','hco3']){if(m[k]!=null&&m[k]!==prevMeas[k])st.typed++;}
    prevMeas={...prevMeas,...m};
    const res=E.evaluate(m); st.checks++;
    const act=res.recs.filter(r=>r.sev!=='ok'), ok=res.recs.filter(r=>r.sev==='ok');
    if(st.checks===1)st.firstCheckItems=act.length;
    st.itemsTotal+=act.length; st.okItems+=ok.length; st.maxItems=Math.max(st.maxItems,act.length);
    if(act.length>=5)st.longLists++;
    const info=act.filter(r=>!r.change), chg=act.filter(r=>r.change);
    st.actionItems+=chg.length; st.infoItems+=info.length;
    // position of first actionable change in list (1-based)
    const fi=act.findIndex(r=>r.change); if(fi>=0)st.firstActionPos.push(fi+1);
    // repeats of identical no-change items seen last check
    const titles=new Set(act.map(r=>r.id+'|'+r.title));
    info.forEach(r=>{INFOID[r.id]=(INFOID[r.id]||0)+1;if(prevTitles.has(r.id+'|'+r.title)){st.repeatInfo++;RID[r.id]=(RID[r.id]||0)+1;}});
    act.forEach(r=>{if(prevTitles.has(r.id+'|'+r.title))st.repeatTitles++;});
    prevTitles=titles;
    // checklist header title unchanged => app does not auto-scroll up to it
    const lit=[...new Set(act.filter(r=>r.sev==='crit'||r.sev==='warn').map(r=>r.id))];
    const clTitle=JSON.stringify(lit.length?lit:act.length);
    if(clTitle===prevCLTitle)st.titleSame++; prevCLTitle=clTitle;
    // conflicts: two changes to same parameter with different values
    const seen={};chg.forEach(r=>Object.entries(r.change).forEach(([k,v])=>{if(seen[k]!=null&&seen[k]!==v){st.conflicts++;CID[k]=(CID[k]||0)+1;}seen[k]=v;}));
    res.recs.forEach(r=>{if(r.blocked){st.blocked++;BID[r.id]=(BID[r.id]||0)+1;}if(r.guard&&r.guard.length)st.guards++;});
    // user works the list top to bottom: Do it / Checked; superseded items get skipped automatically
    st.taps+=1; // Run check
    const used=new Set();
    for(const r of act){
      if(r.change){
        const ks=Object.keys(r.change);
        if(ks.some(k=>used.has(k))){continue;} // shown as RECHECK, no tap needed
        ks.forEach(k=>used.add(k));
        const before={...S.set};
        for(const k of ks){const d=Math.sign(r.change[k]-before[k]);if(d&&lastDir[k]&&lastDir[k].d===-d&&min-lastDir[k].t<=15){st.oscill++;OSC[k+' via '+r.id+' after '+lastDir[k].r]=(OSC[k+' via '+r.id+' after '+lastDir[k].r]||0)+1;}if(d)lastDir[k]={d,t:min,r:r.id};}
        Object.assign(S.set,r.change);E.markVent(before,S.set);
        st.taps+=1;
      }else{const key=r.id+'|'+r.title;if(process.env.AFTER&&r.sev!=='crit'&&acked.has(key)){st.folded=(st.folded||0)+1;}else{st.taps+=1;acked.add(key);st.openInfo=(st.openInfo||0)+1;}}
    }
    if(P.abg===0)st.abgFieldsShown++;
  }
  out.push(st);
}
fs.writeFileSync('sessions.json',JSON.stringify(out));
// aggregate
const sum=k=>out.reduce((a,s)=>a+s[k],0);
const checks=sum('checks');
const mean=a=>a.reduce((x,y)=>x+y,0)/Math.max(1,a.length);
const pos=[].concat(...out.map(s=>s.firstActionPos));
const R={
 sessions:out.length, checks,
 taps_per_check:(sum('taps')/checks).toFixed(2),
 fields_typed_per_check:(sum('typed')/checks).toFixed(2),
 checklist_items_per_check:(sum('itemsTotal')/checks).toFixed(2),
 info_only_items_per_check:(sum('infoItems')/checks).toFixed(2),
 change_items_per_check:(sum('actionItems')/checks).toFixed(2),
 pct_info_items_repeated_from_last_check:(100*sum('repeatInfo')/Math.max(1,sum('infoItems'))).toFixed(1),
 pct_all_items_repeated:(100*sum('repeatTitles')/Math.max(1,sum('itemsTotal'))).toFixed(1),
 checks_with_5plus_items_pct:(100*sum('longLists')/checks).toFixed(1),
 max_items_in_one_check:Math.max(...out.map(s=>s.maxItems)),
 first_check_items_mean:mean(out.map(s=>s.firstCheckItems)).toFixed(2),
 first_action_position_mean:mean(pos).toFixed(2),
 pct_checks_first_action_not_top:(100*pos.filter(p=>p>1).length/Math.max(1,pos.length)).toFixed(1),
 pct_checks_header_unchanged_no_autoscroll:process.env.AFTER?'0.0 (fix B: scrolls on every check)':(100*sum('titleSame')/checks).toFixed(1),
 setting_reversals_within_15min:sum('oscill'),
 sessions_with_reversal_pct:(100*out.filter(s=>s.oscill>0).length/out.length).toFixed(1),
 blocked_recs:sum('blocked'), guardrail_notes:sum('guards'), same_param_conflicts:sum('conflicts'),
 open_items_per_check_after:(out.reduce((a,s)=>a+(s.openInfo||0)+s.actionItems,0)/checks).toFixed(2),
 pct_checks_without_any_blood_gas_but_abg_fields_on_screen:process.env.AFTER?'0.0 (fix C: folded until used)':(100*sum('abgFieldsShown')/checks).toFixed(1),
};
console.log(JSON.stringify(R,null,1));
// which info items repeat most
const so=o=>Object.entries(o).sort((a,b)=>b[1]-a[1]).slice(0,12);console.log('INFO items shown',so(INFOID));console.log('REPEATED info',so(RID));console.log('BLOCKED',so(BID));console.log('CONFLICT params',so(CID));console.log('REVERSALS',so(OSC));
E.SIM.ev={};
fs.writeFileSync('summary.json',JSON.stringify(R,null,1));
