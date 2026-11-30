const fs=require('fs');
const h=fs.readFileSync(require('path').join(__dirname,'../../index.html'),'utf8');
const lines=h.split('\n');
const eng=lines.slice(575,945).join('\n'); // lines 576..945
const pre=`var localStorage={getItem(){return null},setItem(){},removeItem(){}};var document={getElementById(){return null}};var SIM={on:false,min:0};`;
const ctx={};
const code=pre+eng.replace("let S=store.get('vl2-state',null)||blankState();","var S=blankState();")+`
;module.exports={K,evaluate,setS:(x)=>{S=x},getS:()=>S,blankState};`;
fs.writeFileSync('/tmp/eng.js',code);
const E=require('/tmp/eng.js');
// deterministic PRNG
let seed=12345;function rnd(){seed=(seed*1103515245+12345)%2147483648;return seed/2147483648;}
function pick(a){return a[Math.floor(rnd()*a.length)];}
const devs=Object.keys(E.K.dev);const out=[];
for(let n=0;n<600;n++){
  const proto=pick(['cpg92','ards']);const device=pick(devs);
  const sex=pick(['m','f']);const inch=pick([60,62,64,66,68,70,72,74,76]);
  const kg=Math.round((proto==='ards'?E.K.pbwArds(sex,inch):E.K.ibwCpg(sex,inch))*10)/10;
  const actualKg=pick([null,null,40,70]);
  const set={vt:pick([Math.round(4*kg),Math.round(6*kg),Math.round(8*kg),Math.round(9*kg),Math.round(3.5*kg)]),rr:pick([10,14,20,30,35]),peep:pick([0,5,8,10,14,18,20,24]),fio2:pick([0.21,0.3,0.4,0.5,0.6,0.7,0.8,0.9,1.0]),ie:pick([1,2,3,4]),ps:pick([null,null,10,25])};
  const cond={hypox:rnd()<.3,obstr:rnd()<.2,tbi:rnd()<.2,shock:rnd()<.2,chest:rnd()<.2,burn:rnd()<.2,metab:rnd()<.2};
  const opt=(p,v)=>rnd()<p?v:null;
  const m={spo2:opt(.8,pick([80,84,86,88,89,90,92,94,96,98,100])),etco2:opt(.7,pick([10,20,30,34,38,44,46,55,70])),ppeak:opt(.6,pick([3,6,15,24,30,36,45])),pplat:opt(.5,pick([18,22,24,28,30,31,35])),sbp:opt(.5,pick([70,85,95,120])),
    ph:opt(.4,pick([7.05,7.12,7.2,7.28,7.35,7.4,7.5])),paco2:opt(.4,pick([20,30,38,44,50,60,80])),pao2:opt(.3,pick([45,54,60,70,85,120])),hco3:opt(.3,pick([15,20,24,30])),acute:rnd()<.2,stack:rnd()<.2};
  const gap=rnd()<.25?{v:pick([-6,4,8,12])}:null;
  const lastVent=null;
  const S={v:2,pt:{proto,device,kg,actualKg},set:{...set},table:pick(['lo','hi']),cond,timeline:[],gap,lastVent};
  E.setS(S);
  const res=E.evaluate(m);
  const recs=res.recs.map(r=>({id:r.id,sev:r.sev,title:r.title,body:r.body,src:r.src||'',local:!!r.local,change:r.change||null,guard:r.guard||[],blocked:!!r.blocked}));
  const gapAfter=E.getS().gap;
  out.push({input:{proto,device,kg,actualKg,set,table:S.table,cond,m,gap},recs,next:res.next?res.next.id:null,gapAfter});
}
fs.writeFileSync(require('path').join(__dirname,'golden.json'),JSON.stringify(out));
const ids={};out.forEach(o=>o.recs.forEach(r=>ids[r.id]=(ids[r.id]||0)+1));console.log(out.length,ids);
