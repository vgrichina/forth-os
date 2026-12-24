// Render the receiver's static metalwork and sprite sheet at build time.
// BGR24 scanlines for the Nexus panel. The moving pointer is drawn in Forth.
const fs = require('fs'), zlib = require('zlib');
const stations = require('../phone/stations.json');
const count = stations.length;
if (count < 2 || count > 21) throw Error('The tuner fits 2 to 21 stations');
for (const [name,url] of stations) {
  if (!/^[A-Z0-9 .-]{1,16}$/.test(name) || !/^https:\/\/[!-~]+$/.test(url) || url.includes('"'))
    throw Error('Invalid station name or HTTPS stream: '+name);
}
const output = process.argv[2] || 'build/radio.gz';
fs.writeFileSync(require('path').join(require('path').dirname(output),'stations.fth'), [
  'DECIMAL '+count+' CONSTANT STATION-COUNT',
  ': STATION-URL ( n -- a u )',
  ...stations.map(([,url],i)=>'  DUP '+(i+1)+' = IF DROP S" '+url+'" EXIT THEN'),
  '  DROP S" unknown station" ERROR ;',''
].join('\n'));
const {abs, min, max, hypot, sin, cos, PI, atan2, floor, round} = Math;
const W = 1080, H = 1920, face = Buffer.alloc(W*H*3), atlas = [face];
const clamp = t => max(0,min(1,t));
const rgb = (r,g,b) => round(clamp(r/255)*255)*65536 + round(clamp(g/255)*255)*256 + round(clamp(b/255)*255);
const mix = (a,b,t) => { t=clamp(t); const u=1-t;
  return rgb((a>>16)*u+(b>>16)*t, ((a>>8)&255)*u+((b>>8)&255)*t, (a&255)*u+(b&255)*t); };
const add = (c,n) => rgb((c>>16)+n,((c>>8)&255)+n,(c&255)+n);
const at = (x,y) => (y*W+x)*3;
const read = i => face[i]+256*face[i+1]+65536*face[i+2];
function put(x,y,c,a=1) {
  const i=at(x,y); if(a<1)c=mix(read(i),c,a);
  face[i]=c; face[i+1]=c>>8; face[i+2]=c>>16;
}
function rect(x,y,w,h,r,c) {
  for(let j=0;j<h;j++) for(let i=0;i<w;i++){
    const dx=max(0,abs(i+.5-w/2)-w/2+r), dy=max(0,abs(j+.5-h/2)-h/2+r);
    const a=r+.5-(dx||dy ? hypot(dx,dy) : -1);
    if(a>0)put(x+i,y+j,typeof c==='function'?c(i,j,w,h):c,a);
  }
}
function ramp(stops,t) {
  for(let i=2;i<stops.length;i+=2)
    if(t<=stops[i])return mix(stops[i-1],stops[i+1],(t-stops[i-2])/(stops[i]-stops[i-2]));
  return stops[stops.length-1];
}
const gradient = (...stops) => (_,y,w,h)=>ramp(stops,y/(h-1));
function stroke(x,y,X,Y,w,c) {
  const dx=X-x,dy=Y-y,d=dx*dx+dy*dy||1,r=w/2;
  for(let j=floor(min(y,Y)-r);j<=max(y,Y)+r+1;j++)
    for(let i=floor(min(x,X)-r);i<=max(x,X)+r+1;i++){
      const t=clamp(((i-x)*dx+(j-y)*dy)/d),a=r+.5-hypot(i-x-dx*t,j-y-dy*t);
      if(a>0)put(i,j,c,a);
    }
}
// Engraver's alphabet. Each pair gives a point on a six by nine grid.
const paths={
 A:'093069 1757',B:'09005061635404 5465685909',C:'6150100108195968',
 D:'09004062674909',E:'60000969 0454',F:'600009 0454',G:'61501001081959686535',
 H:'0009 6069 0464',I:'103050 3039 1959',J:'106067581908',K:'0009 6005 2469',L:'000969',
 M:'0900356069',N:'09006960',O:'105061685919080110',P:'09005061645505',Q:'105061685919080110 4669',
 R:'09005061635404 3469',S:'615010010314546568591908',T:'0060 3039',U:'000819596860',
 V:'003960',W:'0019355960',X:'0069 6009',Y:'003560 3539',Z:'00600969',
 0:'204061684929080120',1:'123039 1959',2:'01105061630969',3:'006034546568591908',
 4:'49400666',5:'600004546568591908',6:'60500208195968655404',
 7:'006029',8:'105061635414030110 1405081959686554',9:'64540401105061674919',
 '-':'1555','.':'3939',':':'3232 3737'
};
function label(s,x,y,h,c,space=.32,weight=.11) {
  const step=h*(.66+space);
  x-=((s.length-1)*step+h*.66)/2; y-=h/2;
  for(const ch of s){
    if(ch!==' ')for(const p of paths[ch].split(' '))for(let k=2;k<p.length;k+=2)
      stroke(x+p[k-2]*h/9,y+p[k-1]*h/9,x+p[k]*h/9,y+p[k+1]*h/9,h*weight,c);
    x+=step;
  }
}
function circle(x,y,r,f){
  for(let j=-r;j<=r;j++)for(let i=-r;i<=r;i++){
    const d=hypot(i,j); if(d<r+.5)put(x+i,y+j,f(d,atan2(i,-j),i,j),r+.5-d);
  }
}
function cut(x,y,w,h) {
  const b=Buffer.alloc(w*h*3);
  for(let i=0;i<h;i++)face.copy(b,i*w*3,at(x,y+i),at(x+w,y+i));
  return b;
}
function restore(b,x,y,w,h) {for(let i=0;i<h;i++)b.copy(face,at(x,y+i),i*w*3,(i+1)*w*3);}
const cream=0xffebbe, gold=0xe5b975, silver=0xd2d8d8, black=0x080d11;
const polish = a=>cos(2*a+1.1)*48+sin(5*a-.8)*24+cos(9*a)*9;
const metal = (a,l)=>add(0x929ba0,l+polish(a));
const trim=gradient(0,0xecece1,.08,0x717879,.43,0x30363a,.65,0x868886,1,0x242624);
const recess=gradient(0,0x06090c,.5,0x121719,.97,0x30383b,1,0x899293);
// Rolled edge and brushed, blue-black anodized housing.
for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  const d=min(x,W-1-x), v=sin(y*1.77)+sin(y*2.84)+sin(y*.357);
  const c=d<28 ? ramp([0,0x0a0b0e,4,0x464849,8,0xb4b6b0,10,0xebe9de,16,0x5d6467,22,0x242b30,25,0x06080b,27,0x666a66],d)
    : add(0x202a31,11*cos((x-340)/310)+7*cos(y/450)+v*1.65-12*clamp((55-d)/25));
  put(x,y,c);
}
function screw(x,y,a) {
  circle(x,y+2,24,d=>d<21?black:0x778085);
  circle(x,y,19,(d,t)=>metal(t,d>16?cos(t-.5)*-80:16+cos(t+1)*d*2));
  const u=cos(a)*13,v=sin(a)*13;
  stroke(x-u,y-v+1,x+u,y+v+1,6,0xb1b5b4);
  stroke(x-u,y-v,x+u,y+v,5,0x232729);
}
for(const x of [86,994]){screw(x,76,x*.6);screw(x,1846,x*.4);}
label('FORTH',540,90,54,0x090e11,.55,.16); label('FORTH',540,86,54,cream,.55,.15);
for(const dir of [-1,1])for(let i=-1;i<=1;i++)
  stroke(540+dir*192,86+i*13,540+dir*(335-abs(i)*38),86+i*13,4,gold);
const cx=540,cy=661;
circle(cx,cy+12,499,(d,a)=>add(0x080c10,max(0,d-478)*.7));
circle(cx,cy,492,(d,a,x,y)=>{
  const l=cos(a+.62),p=polish(a),grain=sin(d*2.5)*3;
  if(d>486)return add(0x333b41,l*42);
  if(d>476)return metal(a,28+l*64-(d-482)**2*2);
  if(d>455)return metal(a,grain+sin(a*320)*10+8);
  if(d>448)return metal(a,-48-l*65);
  if(d>440)return add(0x11171b,l*10);
  if(d>430)return add(0xd5a65e,p*.68+(d-436)*l*14);
  if(d>414)return add(0x19242a,-l*16-(d-415)*.9);
  let c=mix(0x0b2236,0x215581,clamp(1-d/490-y/1300));
  if(d>314)c=mix(0x112f4b,0x091926,(d-314)/100);
  return add(c,grain*.28-clamp((d-384)/30)*14+cos(a*2)*2);
});
const point=(a,r)=>[cx+sin(a)*r,cy-cos(a)*r];
function arc(r,a,b,w,c) {for(let i=0;i<200;i++)stroke(...point(a+(b-a)*i/200,r),...point(a+(b-a)*(i+1)/200,r),w,c);}
const unit=PI/150;
for(const r of [397,317,312])arc(r,-96*unit,96*unit,2,r===312?0x8198a4:gold);
const divisions=count>14?4:6, last=(count-1)*divisions;
for(let i=-divisions;i<=last+divisions;i++){
  const a=(i/last*120-60)*unit, major=i>=0&&i<=last&&i%divisions===0;
  if(abs(a)>96*unit)continue;
  stroke(...point(a,390),...point(a,major?324:i%(divisions/2)===0?350:368),major?6:2.4,major?gold:cream);
  if(major)label(String(1+i/divisions).padStart(2,'0'),...point(a,276),min(30,274/(count-1)),cream,.2,.13);
}
label('NET',cx-114,517,16,0xc2d6da,.35,.12);
label('MP3',cx+114,517,16,0xc2d6da,.35,.12);
// Turned spindle with concentric machining marks.
circle(cx,cy+10,115,(d,a)=>add(0x07111a,d*.06));
circle(cx,cy,109,(d,a,x,y)=>{
  if(d>101)return metal(a,cos(a+.6)*50);
  if(d>87)return add(0x50545a,cos(a*96)*33+polish(a)*.42);
  if(d>80)return add(0xc8984b,polish(a)+10);
  if(d>72)return add(0x14171a,cos(a+.7)*20);
  return metal(a,sin(d*2.4)*6+cos(a+.6)*15+30-d*.28);
});
circle(cx,cy,19,(d,a)=>d>15?0x182532:add(0xc99855,polish(a)));
// Curved glass highlight.
for(let y=cy-410;y<cy+410;y++)for(let x=cx-410;x<cx+410;x++){
  const d=hypot(x-cx,y-cy);if(d>410)continue;
  const h=clamp((cy-125-y-.36*(x-cx)+.0006*(x-cx)**2)/5);
  put(x,y,0xb4e3ff,h*(.035+.085*d/410)+.085*clamp((d-400)/10));
}
rect(301,806,478,146,26,trim);rect(305,810,470,138,23,0x06090c);
rect(311,816,458,126,18,gradient(0,0x100f0e,.5,0x291e13,1,0x120f0b));
arc(386,2.5,2*PI-2.5,2,gold);
// Spring-loaded piano keys, recessed into a common well.
rect(65,1184,950,226,36,recess);rect(71,1190,938,212,30,black);
const keys=['PREVIOUS','PLAY','NEXT'];
function key(i,down){
  const x=84+i*308, y=1201+(down?12:0), mid=x+148;
  rect(x,1200,296,192,18,0x101114);
  rect(x,y,296,190-(down?12:0),18,down?0x685231:0x695c4b);
  rect(x+1,y,294,down?175:181,17,down?0xb38947:0xc8bba3);
  rect(x+4,y+2,288,down?167:165,14,down?
    gradient(0,0x796243,.1,0xbb8b4c,.55,0xe5b46e,1,0xb28b4b):
    gradient(0,0xfffaec,.08,0xefe6cf,.62,0xd2c5a9,.95,0xf7ecd1,1,0xc7bca3));
  rect(mid-42,y+20,84,12,6,0x625942); rect(mid-39,y+22,78,8,4,down?0xff4424:0x251e1a);
  if(down)rect(mid-32,y+24,64,3,1,0xffed80);
  const ink=0x292927;
  if(i===1&&down)rect(mid-21,y+57,42,42,4,ink);
  else {
    const dir=i===0?-1:1;
    for(let j=-21;j<=21;j++)stroke(mid+dir*(j-3),y+78-(21-j)*.55,mid+dir*(j-3),y+78+(21-j)*.55,3,ink);
    if(i!==1)stroke(mid+dir*24,y+56,mid+dir*24,y+100,6,ink);
  }
  label(down?'STOP':keys[i],mid,y+134,22,0x2b2a27,.36,.15);
}
for(let i=0;i<3;i++)key(i,false);
// Two knurled bakelite controls with a bevel, a brushed insert and travel stops.
function knob(x,volume){
  const y=1645;
  for(let i=-12;i<=12;i++){
    const a=i*PI/18, mark=volume?i%3===0:i%10===0;
    if(!volume&&abs(i)>10)continue;
    const point=r=>[x+r*sin(a),y-r*cos(a)];
    stroke(...point(151),...point(mark?175:161),mark?5:2,mark?cream:0xa2adb0);
  }
  if(volume){
    label('-',x-166,y+101,22,cream,.2,.16);
    stroke(x+155,y+101,x+177,y+101,3,cream);
    stroke(x+166,y+90,x+166,y+112,3,cream);
  }else for(const i of [-1,0,1]){
    const a=i*PI*100/180;
    if(i!==0||count%2)label(String(1+(i+1)*(count-1)/2),x+192*sin(a),y-192*cos(a),21,cream,.2,.14);
  }
  circle(x,y+9,143,(d,a)=>add(0x070c0e,d*.04));
  circle(x,y,140,(d,a)=>{
    const l=cos(a+.58),cut=cos(a*80);
    if(d>132)return metal(a,(d-136)*14*l);
    if(d>126)return 0x0b1115;
    if(d>106)return add(0x313639,cut*17+cos(160*a)*6+l*13-abs(d-119));
    if(d>101)return add(0x101417,l*10);
    if(d>94)return add(0xd2a665,polish(a)*.5+(d-97)*l*16);
    if(d>87)return metal(a,-30-50*l);
    return metal(a,23+sin(d*2.6)*7+cos(2*a+1.15)*32);
  });
  label(volume?'VOLUME':'TUNING',x,1844,23,cream,.41,.13);
}
knob(250,true);knob(830,false);
rect(435,1468,210,105,18,recess);
for(let j=0;j<4;j++)rect(441,1476+j*24,198,15,7,gradient(0,0xb6bdba,.2,0x818c90,.45,0x535e63,1,0x1b2227));
circle(540,1695,99,(d,a)=>d>92?add(0x171d20,cos(a+.5)*-23):d>81?metal(a,cos(a+.55)*(d-87)*8):0x050709);
circle(540,1695,73,(d,a,x,y)=>add(0x9c271b,cos(a+.5)*d*.31+16-34*clamp((d-60)/12)+30*clamp((-y-29)/5)));
for(let i=0;i<120;i++){
  const t=.68+(2*PI-1.36)*i/120;
  stroke(540+sin(t)*34,1695-cos(t)*34,540+sin(t+.05)*34,1695-cos(t+.05)*34,8,cream);
}
stroke(540,1653,540,1693,8,cream);
label('EXIT',540,1844,23,silver,.41,.13);
// All sprites are opaque and replace their own patch of the panel.
function patch(x,y,w,h,fn){
  const old=cut(x,y,w,h); fn(); atlas.push(cut(x,y,w,h)); restore(old,x,y,w,h);
}
patch(392,1200,296,192,()=>key(1,true));
for(const s of ['READY','TUNING','ON AIR','NO WI-FI','OFFLINE','TRY AGAIN']){
  patch(324,830,432,98,()=>{
    const live=s==='ON AIR', x=live?421:540,h=live?25:36;
    for(const [w,col] of [[.38,0x4b2813],[.24,0x9c4c12],[.13,0xffc360]])
      label(s,x,879,h,col,.35,w);
  });
}
patch(444,1820,192,48,()=>{
  rect(444,1820,192,48,0,(i,j)=>add(0x202a31,11*cos((444+i-340)/310)+7*cos((1820+j)/450)+(sin((1820+j)*1.77)+sin((1820+j)*2.84)+sin((1820+j)*.357))*1.65));
  label('STOP',540,1844,23,cream,.41,.13);
});
const segs=['abcdef','bc','abged','abgcd','fgbc','afgcd','afgecd','abc','abcdefg','abfgcd',':'];
for(const s of segs)patch(515,844,44,70,()=>{
  const parts=[[524,852,549,852],[553,857,553,874],[553,884,553,901],[524,906,549,906],[520,884,520,901],[520,857,520,874],[524,879,549,879]];
  if(s===':'){for(const y of [866,892])stroke(537,y,537,y,7,0xffb54d);return;}
  parts.forEach((p,i)=>stroke(...p,5,s.includes('abcdefg'[i])?0xffb54d:0x382613));
});
for(const [name] of stations)patch(360,960,360,56,()=>{
  const h=min(26,342/name.length);
  label(name,540,990,h,0x071019,.31,.18);
  label(name,540,988,h,cream,.31,.13);
});
const data=Buffer.concat(atlas);
fs.writeFileSync(output,zlib.gzipSync(data,{level:6}));
