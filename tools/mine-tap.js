#!/usr/bin/env node
// With the phone reserved and winmine_wep running in NEW-BOX:
// node tools/mine-tap.js WEB 54 272 202 272
// Pairs are CSS coordinates on the page. This plays the current board.
const { spawnSync } = require('child_process');
const [owner,...args] = process.argv.slice(2);
if (!owner || !args.length || args.length%2 || !args.every(x=>/^\d+$/.test(x) && +x<65536))
  throw Error('usage: mine-tap.js LOCK_NAME x y [x y ...]');
const lines = ['HEX'];
function send(){
  if(lines.some(s=>s.length>250))throw Error('USB line too long');
  const run=spawnSync(process.execPath,[require.resolve('./phone.js'),'run',owner,'-t','60',...lines.splice(0)],{encoding:'utf8'});
  if(run.error)throw run.error;
  if(run.status || /^threw /m.test(run.stdout)){
    console.error(run.stderr,run.stdout.slice(-1200));process.exit(1);
  }
  return run.stdout;
}
lines.push('S" NEW-BOX" WEB-RUN @ .');
const box=send().match(/^([1-9A-F][0-9A-F]*) +ok/m)?.[1];
if(!box)throw Error('No page in NEW-BOX');
const js=s=>`S" ${s}" ${box} S" SCRIPT>" WEB-RUN DROP`;
// Sample the logical canvas, excluding the cursor overlay and score.
// Map from page CSS pixels through Wine's scaled presentation first.
const setup=[
  "globalThis.__mineProbe={r:wineShell.renderer};0",
  "Object.assign(__mineProbe,{c:__mineProbe.r.canvas,w:Object.values(__mineProbe.r.windows).find(a=>a.visible&&a.title==='Minesweeper')});0",
  "__mineProbe.read=function(){return new Uint32Array(this.r.ctx.getImageData(this.x,this.y,16,16).data.buffer)};0",
  "__mineProbe.map=function(a,b){const c=this.c,d=c.getBoundingClientRect();return this.r._mapExclusiveInputPoint((a-d.left)*c.width/d.width,(b-d.top)*c.height/d.height)};0",
  "__mineProbe.cell=function(a,b){const p=this.map(a,b),x=this.w.x+15,y=this.w.y+96;this.x=x+16*Math.floor((p.x-x)/16);this.y=y+16*Math.floor((p.y-y)/16)};0",
  "__mineProbe.start=function(a,b){this.cell(a,b);this.before=this.read();this.ms=null;this.q=wineShell.currentWine._cooperativeQuantumBlocks;this.t=performance.now()};0",
  "__mineProbe.check=function(){if(this.ms!==null)return;const t=performance.now(),v=this.read();for(let i=0;i<v.length;i++)if(v[i]!==this.before[i]){this.ms=Math.round(t-this.t);break}};0",
  "__mineProbe.result=function(){return ['CELL',this.x,this.y,'quantum',this.q,this.ms===null?'unchanged':this.ms+' ms'].join(' ')};!!__mineProbe.w"
];
lines.push(...setup.map(js));
for(let i=0;i<args.length;i+=2){
  const [x,y]=args.slice(i,i+2).map(Number);
  lines.push(js(`__mineProbe.cell(${x},${y});((p)=>p.x>=p.w.x+15&&p.x+16<=p.w.x+p.w.w&&p.y>=p.w.y+96&&p.y+16<=p.w.y+p.w.h)(__mineProbe)`));
}
if((send().match(/^true\s*$/gm)||[]).length!==1+args.length/2)
  throw Error('Minesweeper window missing or tap outside the board');
const tick=(x,y,k)=>`${x.toString(16)} ${y.toString(16)} ${k} ${box} S" INPUT>" WEB-RUN DROP`;
const check=js('__mineProbe.check()');
for(let i=0;i<args.length;i+=2){
  const [x,y]=args.slice(i,i+2).map(Number);
  // One REPL line keeps host round trips out of the first sample.
  lines.push([js(`__mineProbe.start(${x},${y})`),tick(x,y,1),tick(x,y,3),check].join(' '));
  for(let n=0;n<8;n++)lines.push(tick(0,0,0)+' '+check);
  lines.push(js('__mineProbe.result()'));
}
lines.push(js('delete globalThis.__mineProbe'));
const output=send();
const results=[...output.matchAll(/^CELL .+$/gm)].map(m=>m[0]);
if(results.length!==args.length/2){
  console.error(output.slice(-1200));process.exit(1);
}
results.forEach((s,i)=>console.log('tap',args[2*i],args[2*i+1],s));
if(results.some(s=>s.includes('unchanged')))process.exitCode=1;
