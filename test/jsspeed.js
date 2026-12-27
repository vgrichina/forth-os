#!/usr/bin/env node
// How fast is the JavaScript engine? Programs and frames of demos, in microseconds, best of a few calls.
//   node test/jsspeed.js [js|arm|x86] [name ..]
//   node test/jsspeed.js phone=NAME [name ..]     after node tools/phone.js lock NAME
//   node test/jsspeed.js files DIR      the same for the phone: DIR/speed.fth and DIR/speed.txt, to send and INCLUDE there
// Each script leaves a function f; it is called once to compile it, then up to 5 times by the clock. `after` says what must come out
const { boot } = require('./js262.js'), fs = require('fs');
// The same arithmetic as tools/wasm-bench/kernels.wat, with a JS callee.
// Stay below the execution limit on slower targets even when allocating an object per call.
const calls = body => [`function step(x,n,k,m){${body}}
  function f(){let x=0x12345678;for(let i=0;i<20000;i++)x=step(x,1,17,0x87654321|0);return x}`, '305739896'];
const PROGRAMS = {
  calls: calls('return (x+k)^m'),
  arguments: calls('return (arguments[0]+arguments[2])^arguments[3]'),
  strictArgs: calls('"use strict";return (arguments[0]+arguments[2])^arguments[3]'),
  loop: ['function f(){let s=0;for(let i=0;i<1e6;i++)s+=i;return s}', '499999500000'],
  fib: ['function fib(n){return n<2?n:fib(n-1)+fib(n-2)}function f(){return fib(25)}', '75025'],
  nbody: [`function f(){const B=[[0,0,0,0,0,0,39.47],[4.84,-1.16,-.10,.6,2.8,-.02,.037],[8.34,4.12,-.4,-1.01,1.8,.008,.011],[12.89,-15.11,-.22,1.08,.86,-.01,.0017],[15.37,-25.9,.179,.979,.594,-.034,.002]]
    .map(a=>({x:a[0],y:a[1],z:a[2],vx:a[3],vy:a[4],vz:a[5],m:a[6]}));
    for(let n=0;n<10000;n++){for(let i=0;i<5;i++){const a=B[i];for(let j=i+1;j<5;j++){const b=B[j],dx=a.x-b.x,dy=a.y-b.y,dz=a.z-b.z,d2=dx*dx+dy*dy+dz*dz,g=.01/(d2*Math.sqrt(d2));
      a.vx-=dx*b.m*g;a.vy-=dy*b.m*g;a.vz-=dz*b.m*g;b.vx+=dx*a.m*g;b.vy+=dy*a.m*g;b.vz+=dz*a.m*g}}for(const p of B){p.x+=.01*p.vx;p.y+=.01*p.vy;p.z+=.01*p.vz}}
    return B[0].x.toFixed?1:1}`, '1'],
  methods: ['class C{constructor(){this.n=0}add(k){this.n+=k;return this}}const c=new C;function f(){c.n=0;for(let i=0;i<1e6;i++)c.add(i&3);return c.n}', '1500000'],
  objects: ['let k;function f(){k=0;for(let i=0;i<1e5;i++){const o={x:i,y:[i,1]};k+=o.y[1]}return k}', '100000'],
  // frames of demos. ctx is an object whose methods do nothing: the cost of the canvas itself is not in here
  balls: [`const W=640,H=400,balls=[],ctx={fillStyle:'',beginPath(){},arc(x,y,r,a,b){this.n++},fill(){},clearRect(){},n:0};let seed=1;const rnd=()=>(seed=seed*16807%2147483647)/2147483647;
    for(let i=0;i<500;i++)balls.push({x:rnd()*W,y:rnd()*H,vx:rnd()*4-2,vy:rnd()*4-2,r:3+rnd()*9,color:'#'+i});
    function f(){ctx.clearRect(0,0,W,H);for(const b of balls){b.x+=b.vx;b.y+=b.vy;if(b.x<b.r||b.x>W-b.r)b.vx=-b.vx;if(b.y<b.r||b.y>H-b.r)b.vy=-b.vy;
      ctx.fillStyle=b.color;ctx.beginPath();ctx.arc(b.x,b.y,b.r,0,Math.PI*2);ctx.fill()}return balls.length}`, '500'],
  matrices: [`const F=typeof Float32Array==='undefined'?n=>new Array(n).fill(.5):n=>new Float32Array(n).fill(.5),A=F(16),B=F(16),O=F(16);
    function mul(o,a,b){for(let i=0;i<4;i++){const b0=b[i*4],b1=b[i*4+1],b2=b[i*4+2],b3=b[i*4+3];
      o[i*4]=b0*a[0]+b1*a[4]+b2*a[8]+b3*a[12];o[i*4+1]=b0*a[1]+b1*a[5]+b2*a[9]+b3*a[13];o[i*4+2]=b0*a[2]+b1*a[6]+b2*a[10]+b3*a[14];o[i*4+3]=b0*a[3]+b1*a[7]+b2*a[11]+b3*a[15]}return o}
    function f(){for(let i=0;i<3000;i++)mul(O,A,B);return O[5]}`, '1'],
  particles: [`class P{constructor(x,y,a){this.reset(x,y,a)}reset(x,y,a){this.x=x;this.y=y;this.vx=Math.sqrt(a)*.5;this.vy=-a*.1;this.life=50+a%50}
      step(){this.vy+=.05;this.x+=this.vx;this.y+=this.vy;this.life--;return this.life>0}}
    const list=[];for(let i=0;i<2000;i++)list.push(new P(0,0,i));let n=0;
    function f(){for(let i=0;i<list.length;i++){const p=list[i];if(!p.step())p.reset(320,200,i);n++}return list.length}`, '2000'],
  pixels: [`const D=typeof Uint8ClampedArray==='undefined'?new Array(4*160*100).fill(0):new Uint8ClampedArray(4*160*100);let t=0;
    function f(){t++;for(let y=0,p=0;y<100;y++)for(let x=0;x<160;x++,p+=4){const v=x*x+y*y+t*8;D[p]=v&255;D[p+1]=(v>>2)&255;D[p+2]=(x^y)&255;D[p+3]=255}return D[3]}`, '255'],
  // web/sparks.htm's frame with 2000 sparks (GLSL's demo hit the script time limit there), without the GL calls
  sparks: [`const N=2000,pos=new Float32Array(N*2),heat=new Float32Array(N),vel=new Float32Array(N*2);for(let i=0;i<N;i++){pos[i*2]=i%97/48.5-1;pos[i*2+1]=i%89/44.5-1}
    let fx=.3,fy=-.2,pull=1,ms=0;
    function f(){ms+=16;const dt=.016;for(let i=0;i<N;i++){const k=i*2;let dx=fx-pos[k],dy=fy-pos[k+1];const d=Math.hypot(dx,dy)+.05;
      const g=pull?2/d:0;vel[k]+=(dx/d*g-pos[k]*.3+Math.sin(ms/900+i)*.2)*dt;vel[k+1]+=(dy/d*g-pos[k+1]*.3+Math.cos(ms/700+i)*.2)*dt;
      vel[k]*=.985;vel[k+1]*=.985;pos[k]+=vel[k]*dt;pos[k+1]+=vel[k+1]*dt;heat[i]=Math.min(1,Math.hypot(vel[k],vel[k+1]))}return heat.length}`, '2000'],
  alive: ['const keep=[];for(let i=0;i<1e5;i++)keep.push({a:i,b:[i]});function f(){let g=0;for(let i=0;i<2e5;i++){g+={x:i}.x&1}return g}', '100000'],
};
const WORDS = `VARIABLE T-BEST   VARIABLE T-MEM
: US ( ticks -- us ) F4240 UM* HZ UM/MOD NIP ;
: THE-F ( -- f ) S" f" JS-GLOBAL PROPERTY@ >JS UNDEF >JS 0 JS-CALL ;
: SPEED ( name u text u after u -- ) >R >R >R >R TYPE ."  "
  T-MEM @ 2000000 JS-OPEN  ['] PET? 'JS-PAUSE !  -1 T-BEST !
  R> R> JS-RUN JS> ROT 0= IF ." threw " JS-SAY R> R> 2DROP CR EXIT THEN 2DROP
  THE-F JS> ROT 0= IF ." threw " JS-SAY R> R> 2DROP CR EXIT THEN JS-ERROR R> R> BYTES= 0= IF ." WRONG " THEN
  5 FOR TICKS THE-F JS> 2DROP DROP TICKS SWAP - T-BEST @ UMIN T-BEST ! NEXT
  DECIMAL T-BEST @ US . ." us, code " CODE> @ CODE0 @ - . ." gc " #GCS @ . GC-WORST @ US . ." us" CR HEX ;
`;
module.exports = { PROGRAMS, WORDS };
if (require.main === module) (async () => {
  const args = process.argv.slice(2), phone = args[0] === 'files' && args[1], cpu = args.find(a => /^(js|arm|x86|phone=[\w.-]+)$/.test(a)) || 'arm', names = phone ? [] : args.filter(a => a !== cpu);
  const list = Object.entries(PROGRAMS).filter(([n]) => !names.length || names.includes(n));
  let text = ''; const at = s => { const r = `DATA ${text.length.toString(16).toUpperCase()} + ${s.length.toString(16).toUpperCase()}`; text += s; return r; };
  const runs = list.map(([n, [src, after]]) => `: RUN-IT S" ${n}" ${at(src)} S" ${after}" SPEED ; RUN-IT`).join('\n') + '\n';
  if (phone) { fs.writeFileSync(phone + '/speed.fth', WORDS + runs); fs.writeFileSync(phone + '/speed.txt', text); return; }
  const space = cpu.startsWith('phone=') ? '800000' : 'DATA 1000000 +';
  const out = await boot(cpu, `: PET? ;\n` + WORDS + space + ' T-MEM !\n' + runs, Buffer.from(text), s => { if (/ us|threw|WRONG|rror|\?/.test(s)) console.log(s.replace(/\x01|\x02/g, '')); }, 120000);
  if (!/ us/.test(out)) console.log(out.slice(-800));
  if (/threw|WRONG/.test(out) || list.length !== (out.match(/ us, code /g) || []).length) process.exitCode = 1;
})();
