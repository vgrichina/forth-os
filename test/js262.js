#!/usr/bin/env node
// The JavaScript engine of web/js*.fth on all three machines: scripts go in, what they print must be what node prints.
//   test/js262.js [js] [arm] [x86] [what..]      without a machine: all three
//   test/js262.js phone=NAME own lib host      real ARM64 phone, after node tools/phone.js lock NAME
//   TCG=1 node test/js262.js arm own            emulate a Cortex-A53 even on Apple Silicon
//   TCG=1 ICOUNT=1 node test/js262.js arm lib   use an instruction clock on busy hosts
//     own        our own scripts, below (this is what it does if nothing is named)
//     lib        those that try the built-in library
//     DIR        a folder with name.js and name.expected, or with cases of test262 (its harness folder beside or above it).
//                We have none here: test262 is large and has its own licence. If it is missing, we say so
//     host       objects, functions and values that Forth words give to scripts (web/jshost.fth)
//     damage=N   N damaged scripts: none may fault, or write outside of the engine's memory
//     stress=N   collect garbage at each safe point, or at every N-th, and spoil what is free
//     steps=N    collect in steps of N things (default -1: of about 1 ms; 0: all at once) (with stress: one step at each such safe point); barrier=0 without the barrier
//     fuzz=N     N programs by chance (test/js262-fuzz.js), seed=N
//     only=TEXT  only cases with this in their name     v    show each that fails     raw  the engine with its comments
//     limit=MS   allowance for functional cases (5000, or 20000 for lib and 30000 for host on slow emulated CPUs; deadline tests retain 5000)
require('./ends');
const macOS = require('../mac/build');
process.env.TZ = 'UTC'; process.on('unhandledRejection', () => {});
const fs = require('fs'), path = require('path'), vm = require('vm'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const args = process.argv.slice(2), opt = (n, d) => { const a = args.find(a => a.startsWith(n + '=')); return a ? a.slice(n.length + 1) : d; };
const cpus = args.filter(a => /^(js|arm|x86|phone=[\w.-]+)$/.test(a)), verbose = args.includes('v'), stress = +opt('stress', 0), steps = +opt('steps', -1), barrier = opt('barrier', '1'), damage = +opt('damage', 0), fuzz = +opt('fuzz', 0), only = opt('only', '');
if (!cpus.length) cpus.push('js', 'arm', 'x86');
const dirs = args.filter(a => a.includes('/'));

const nativeArm = macOS.enabled;
const CPU = {
  x86: { files: 'x86 lang text pc console guard room stitch86 stitch ide', data: 0x4000000, qemu: ['qemu-system-i386', '-m', '256'] },
  arm: { files: 'arm64 lang virt console trap room stitch64 stitch', data: 0x44000000,
    qemu: ['qemu-system-aarch64', '-M', 'virt', '-m', '512', '-cpu', 'cortex-a53'] },
  js: { data: 0x4000000 } };
if (cpus.includes('arm') && process.env.ICOUNT) {
  if (!process.env.TCG) throw Error('Use TCG=1 with ICOUNT=1');
  CPU.arm.qemu.push('-accel', 'tcg', '-icount', 'shift=0,align=off,sleep=off');
}
const FILES = cpu => [...{ js: ['jsjs'], arm: ['js64'], x86: ['js86'] }[cpu], 'jsheap', 'jsnum', ...cpu === 'arm' ? [] : ['jsops'], 'jsval', 'jslex', 'jsparse', 'jsrun', 'jscoro', 'jsgen', 'jslib', 'jspre', 'jshost', 'jsmath', 'jstext', 'jsbytes', 'jsjson', 'jsdate', 'jsasync', 'jsmaps', 'jsproxy', 'jsuni', 'jsregexp', 'jsuri', 'jsbig', 'jsintl', 'jsiter', 'js', 'jsmods', ...cpu === 'arm' ? ['jsarm'] : []].map(f => `web/${f}.fth`);
// Boots a system with the engine, runs these words, and gives lines of its output to `line`
function boot(cpu, words, data, line, quiet = +opt("quiet", cpu === "x86" ? 120 : 20) * 1000) {
  if (cpu.startsWith('phone=')) return require('../tools/phone-js-run').boot(cpu.slice(6), FILES('arm'), words, data, line);
  const mac = cpu === 'arm' && macOS.enabled;
  const c = CPU[cpu], dir = `build/js262-${mac ? 'mac' : cpu}`; fs.mkdirSync(dir, { recursive: true });
  const w = (n, t) => (fs.writeFileSync(dir + '/' + n, t), dir + '/' + n); w('data', data);
  const vars = w('vars.fth', '0 VP ! HEX 2D00000 DP ! ' + 'FIND-ROOM NATIVE-ON\n'), silent = w('quiet.fth', ': SCREEN DROP ;\n');
  const load = cpu === 'js' ? `CODE LOAD-DATA tell("{const d=process.getBuiltinModule('fs').readFileSync('${dir}/data');new Uint8Array(mem).set(d,0x4000000);const I=new Int32Array(mem);I[0x3FFFFF0>>2]=1;Atomics.notify(I,0x3FFFFF0>>2);}"); Atomics.wait(M,0x3FFFFF0>>2,0) ; LOAD-DATA 4000000 CONSTANT DATA\n`
    : `${c.data.toString(16)} PHYS CONSTANT DATA\n`;
  const sys = cpu === 'js' ? ['forth/js.fth', 'forth/lang.fth', 'web-os/host.fth', 'forth/text.fth', 'forth/font.fth', 'web-os/screen.fth', 'forth/console.fth', 'web-os/ticks.fth', 'forth/room.fth']
    : c.files.split(' ').flatMap(f => f === 'console' ? [silent, 'forth/console.fth'] : `forth/${f}.fth`);
  // the image holds 512 KB: the engine goes in without its \ comments (raw: as it is, for the line numbers of errors)
  const strip = t => { let inText = false; return t.split('\n').map(l => {
    if (inText) { if (/^\}TEXT/.test(l)) inText = false; return l; }
    if (/(^|\s)TEXT\{(\s|$)/.test(l)) { inText = !/\}TEXT/.test(l); return l; }
    const m = l.match(/(^|\s)\\(\s|$)/); if (!m) return l.replace(/\s+$/, '');
    const before = l.slice(0, m.index); return (before.match(/"/g) || []).length % 2 ? l : before.replace(/\s+$/, ''); }).filter(l => l).join('\n') + '\n'; };
  const engine = FILES(cpu).map(f => args.includes('raw') ? f : w(path.basename(f), Buffer.from(strip(fs.readFileSync(f, 'latin1')), 'latin1')));
  const body = [vars, ...engine, w('test.fth', 'HEX ' + load + words + '\nBYE\n')];
  if (mac) {
    macOS.image(dir + '/forth.img', body, { room: true, system: true });
  } else execFileSync('node', ['tools/cross.js', dir + '/forth.img', 'forth/core.fth', 'forth/boot.fth', ...sys, ...body, 'forth/start.fth']);
  if (cpu === 'arm' && !mac) { const b = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(b); fs.writeFileSync(dir + '/forth.img', Buffer.concat([b, fs.readFileSync(dir + '/forth.img')])); }
  const how = cpu === 'arm' ? ['-kernel', dir + '/forth.img'] : ['-kernel', 'build/bootvm', '-initrd', dir + '/forth.img'];
  const outFile = w('out', '');
  return new Promise((done, reject) => {
    const q = mac ? macOS.test(dir, c.data) :
      cpu === 'js' ? spawn('node', ['vm/js.js', dir + '/forth.img']) : spawn(c.qemu[0], [...c.qemu.slice(1), ...how, '-device', `loader,file=${dir}/data,addr=${c.data},force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
    let rest = '', all = '', t; const kill = () => q.kill('SIGKILL'), wind = () => { clearTimeout(t); t = setTimeout(() => { all += '\n[no sound for long]'; kill(); }, quiet); }; wind();
    const got = d => { wind(); all += d = String(d).replace(/\r/g, ''); fs.appendFileSync(outFile, d); const l = (rest + d).split('\n'); rest = l.pop(); for (const s of l) line(s); if (/forth-os \w+\n/.test(all)) setTimeout(kill, 300); };
    q.on('error', reject);
    q.stdout.on('data', got); q.stderr.on('data', got); q.on('close', (status, signal) => {
      clearTimeout(t); if (rest) line(rest); fs.writeFileSync(outFile, all);
      if (mac && status !== 0) reject(Error(`Native host exited with ${signal || status} near ${all.slice(-160)}`));
      else done(all);
    });
  });
}
// What the host cases use: nodes 1 to FFF; each knows the one above it, and lives as long as that is reached. 1 lives anyway
const HOSTWORDS = `VARIABLE NODE   VARIABLE ELEM   VARIABLE #GONE   VARIABLE COLOR   4000 BUFFER UPS
: UP ( n -- a ) 4 * UPS + ;
: MORE-NODES ( n -- ) UP @ ?DUP IF ELEM @ HOST-LIVE THEN ;
: ONE-GONE ( n -- ) DROP 1 #GONE +! ;
: FIRST-LIVES ( -- ) ELEM @ IF 1 ELEM @ HOST-LIVE THEN ;
: H-NODE ( -- v ) 0 ARG V>INT FFF AND ELEM @ HOST ;
: H-ID ( -- v ) NODE @ THIS-HOST INT>V ;
: H-UP ( -- v ) NODE @ THIS-HOST UP @ DUP IF ELEM @ HOST ELSE DROP NULL THEN ;
: H-UP! ( -- v ) 0 ARG ELEM @ HOST? IF NODE @ THIS-HOST UP ! ELSE S" not a node" JS-TYPEERROR THEN UNDEF ;
: H-TWICE ( -- v ) ELEM @ THIS-HOST 2* INT>V ;
: AT@ ( n key -- v -1 | 0 ) DUP 0< 0= IF DUP 3 < IF SWAP A * + INT>V -1 ELSE 2DROP 0 THEN EXIT THEN
  KEY-TEXT S" color" BYTES= IF DROP COLOR @ INT>V -1 ELSE DROP 0 THEN ;
: AT! ( v n key -- f ) NIP DUP 0< IF KEY-TEXT S" color" BYTES= ELSE DROP 0 THEN IF V>INT COLOR ! -1 ELSE 2DROP 0 THEN ;
: H-GC ( -- v ) 1 WANT-GC ! 1 JCTX ! UNDEF ;
: H-GONE ( -- v ) #GONE @ INT>V ;
: H-LOSE ( -- v ) 0 ARG ELEM @ HOST? IF ELEM @ HOST-GONE THEN UNDEF ;
: H-KEEP ( -- v ) 0 ARG KEEP INT>V ;
: H-UNKEEP ( -- v ) 0 ARG V>INT UNKEEP UNDEF ;
: H-CALL ( -- v ) 0 ARG V>INT KEPT >JS UNDEF >JS 1 ARG >JS 1 JS-CALL IF JS> ELSE JS> V>TEXT TEXT>V THEN ;
: H-TEXT ( -- v ) 0 ARG V>TEXT TEXT>V ;
: H-FLOAT ( -- v ) 0 ARG V>FLOAT INT>V ;
: H-FLOATED ( -- v ) 0 ARG V>FLOAT FLOAT>V ;
: SAID ( v -- ) V>TEXT TYPE CR ;
: LOST ( p v -- ) 4 EMIT ." lost " SAID 2DROP ;
: THREW ( v -- ) 4 EMIT ." threw " SAID ;
: H-LOADED ( -- v ) 1 ARG V>TEXT 0 ARG V>INT JS-LOADED UNDEF ;
: H-NOTLOADED ( -- v ) 1 ARG V>TEXT 0 ARG V>INT JS-NOT-LOADED UNDEF ;
: H-MODULE ( -- v ) 0 ARG V>TEXT 1 ARG V>TEXT JS-MODULE DROP JS> ;
: T-FETCH ( url n -- ) DUP >R >R >R >R S" fetchModule" JS-GLOBAL PROPERTY@ >JS UNDEF >JS R> R> >JS R> INT>V >JS 2 JS-CALL
  IF JDROP R> DROP ELSE JS> 2DROP S" fetchModule threw" R> JS-NOT-LOADED THEN ;
: HOST-THINGS ( -- )
  ['] T-FETCH 'JS-FETCH !  S" loaded" 2 ['] H-LOADED JS-GLOBAL METHOD  S" notLoaded" 2 ['] H-NOTLOADED JS-GLOBAL METHOD  S" runModule" 2 ['] H-MODULE JS-GLOBAL METHOD
  ['] LOST 'JS-REJECTED !  ['] THREW 'JS-THREW !  0 #GONE ! 0 COLOR ! UPS 4000 ERASE  0 ELEM !  ['] FIRST-LIVES 'HOST-ROOTS !
  0 S" Node" HOST-CLASS NODE !  ['] MORE-NODES ['] ONE-GONE NODE @ CLASS-LIFE  ['] AT@ ['] AT! NODE @ HOST-INDEX
  S" id" ['] H-ID 0 NODE @ CLASS-PROTO ACCESSOR  S" up" ['] H-UP ['] H-UP! NODE @ CLASS-PROTO ACCESSOR
  NODE @ S" Elem" HOST-CLASS ELEM !  S" twice" 0 ['] H-TWICE ELEM @ CLASS-PROTO METHOD
  S" node" 1 ['] H-NODE JS-GLOBAL METHOD  S" gc" 0 ['] H-GC JS-GLOBAL METHOD  S" gone" 0 ['] H-GONE JS-GLOBAL METHOD  S" lose" 1 ['] H-LOSE JS-GLOBAL METHOD
  S" keep" 1 ['] H-KEEP JS-GLOBAL METHOD  S" unkeep" 1 ['] H-UNKEEP JS-GLOBAL METHOD  S" callkept" 2 ['] H-CALL JS-GLOBAL METHOD
  S" text" 1 ['] H-TEXT JS-GLOBAL METHOD  S" float" 1 ['] H-FLOAT JS-GLOBAL METHOD  S" floated" 1 ['] H-FLOATED JS-GLOBAL METHOD
  S" five" 5 INT>V JS-GLOBAL PROPERTY  S" six" S" five" JS-GLOBAL PROPERTY@ V>INT 1+ INT>V JS-GLOBAL PROPERTY ;
`, REST = 'for(let i=0;i<3;i++){}', HOSTS = [
  ['five+six', '= 11'], ['node(1)===node(1)', '= true'], ['node(1)===node(2)', '= false'], ['node(7).id', '= 7'], ['node(7).twice()', '= 14'], ['String(node(7))', '= [object Object]'],
  ['node(1) instanceof Elem&&node(1) instanceof Node&&Object.getPrototypeOf(Elem)===Node&&Elem.name+node.length', '= Elem1'], ['new Elem', '! TypeError'], ['Elem()', '! TypeError'], ['(()=>{let r=[];for(const C of [Elem,Node])try{new C;r.push(1)}catch(e){r.push(e instanceof TypeError)}try{Elem()}catch(e){r.push(e.message)}return r.join()})()', '= true,true,Illegal constructor'],
  ['(()=>{let s="x".repeat(1000);try{for(;;)s+=s}catch(e){}s=0;const a=[];try{for(;;)a.push(new Array(1000).fill(a.length))}catch(e){}a.length=0;return [1,2,3].map(x=>x*2).join()})()', '= 2,4,6'],   // memory comes back after it ran out
  ['(function(){const d={k:[' + '[1,"a",{b:2,c:[3]}],'.repeat(4000) + '],m:{' + Array.from({length: 2000}, (_, i) => 'p' + i + ':["i",' + i + ']').join() + '}};return d.k.length+d.k[3999][2].c[0]+d.m.p1999[1]})()', '= 6002'],   // a literal too big for one word
  ['({__proto__:Elem.prototype}).id', '! TypeError'], ['Elem.prototype.id', '! TypeError'], ['node(3).twice.call({})', '! TypeError'], ['"use strict";node(3).id=4', '! TypeError'], ['node(3).id=4;node(3).id', '= 3'],
  ['node(4)[2]+"|"+node(4)[3]+"|"+node(4).zork', '= 42|undefined|undefined'], ['let n=node(4);n.color=9;n.color+node(5)["co"+"lor"]', '= 18'], ['let s=0;for(let i=0;i<9;i++){const n=node(i%3+1);n.color=i;s+=n.color+n[i%3]}s', '= 225'],
  ['node(4).foo=5;node(4)[7]=6;node(4).foo+node(4)[7]+(node(5).foo===undefined)', '= 12'], ['let n=node(2);n.up=node(3);n.up.id', '= 3'], ['node(2).up', '= null'], ['node(2).up={}', '! TypeError'],
  ['node(2).tag="x";gc();' + REST + 'node(2).tag', '= undefined'], ['node(1).tag="x";gc();' + REST + 'node(1).tag', '= x'], ['let n=node(2);n.tag="x";gc();' + REST + 'node(2).tag', '= x'],
  ['node(1).up=node(2);node(2).up=node(3);node(3).tag="x";gc();' + REST + 'node(3).tag', '= x'], ['for(let i=1;i<200;i++)node(i);gc();' + REST + 'gone()', '= 198'], ['for(let j=0;j<20;j++){for(let i=1;i<1000;i++)node(i).a=[i];gc()}' + REST + 'let s=0;for(let i=1;i<1000;i++)s+=node(i).a?1:0;s', '= 1'],
  ['let n=node(2);lose(n);n.id', '! TypeError'], ['let n=node(2);lose(n);node(2)===n', '= false'], ['let n=node(2);lose(n);n[1]', '= undefined'],
  ['let h=keep(x=>x*2);gc();' + REST + 'callkept(h,21)', '= 42'], ['let h=keep(x=>{throw Error("no "+x)});callkept(h,1)', '= Error: no 1'], ['let a=keep(1),b=keep(2);unkeep(a);let c=keep(3);[a===c,b].join()', '= true,2'], ['let h=keep(x=>x?callkept(h,x-1)+1:0);callkept(h,20)', '= 20'],
  ['text("a\\u00e9\\u20ac\\u{1F600}")==="a\\u00e9\\u20ac\\u{1F600}"', '= true'], ['text({toString(){return "yes"}})', '= yes'], ['text({toString(){throw 5}})', '! 5'], ['text(Symbol())', '! TypeError'],
  ['float(1.5).toString()+"|"+floated(0.1)+"|"+floated(1e300)+"|"+floated("2.5")', '= 1069547520|0.10000000149011612|Infinity|2.5'],
  ['class B extends Elem{constructor(){super()}};new B', '! TypeError'], ['function A(){return node(9)};A.prototype=Elem.prototype;class B extends A{x=5;hi(){return this.id+this.x}};Object.setPrototypeOf(node(9),B.prototype);new B().hi()', '= 14'],
  ['Object.keys(node(3)).length', '= 0'], ['let n=node(3);n.a=1;n.b=2;let r="";for(let k in n)r+=k+",";r', '= a,b,twice,id,up,'],
  ['Object.setPrototypeOf(globalThis,node(4));let r=[];for(let i=0;i<3;i++){node(4).color=i;r.push(color,globalThis.color)}for(let i=0;i<2;i++)color=9;r.push(color,node(4).color);r.join()', '= 0,0,1,1,2,2,9,2'],
  ['Promise.reject(1);Promise.reject(2).catch(()=>{});const p=Promise.reject(3);queueMicrotask(()=>p.catch(()=>{}));Promise.resolve().then(()=>{throw Error("e")});(async()=>{await 0;throw 6})();queueMicrotask(()=>{throw 5});0', '= 0', 'threw 5,lost 1,lost Error: e,lost 6'],
  ['const seen=[],p=Promise.resolve(2);Object.defineProperty(p,"constructor",{get(){seen.push("constructor");return Promise}});const thenable={get then(){seen.push("get then");return f=>{seen.push("call then");f(3)}}};(async()=>{seen.push(await 0);seen.push(await p);seen.push(await thenable);print(seen.join())})();queueMicrotask(()=>seen.push("micro"));seen.push("sync");0',
    '= 0', null, ['sync,0,constructor,micro,2,get then,call then,3']],
  ['/^(a|a)+$/.test("a".repeat(60)+"b")', '! the script was stopped'], ['Promise.resolve().then(()=>{for(;;);});1', '= 1', 'threw the script was stopped'],
  ["files={\"/a.js\":\"export let x=1;export function inc(){x++}export default 7;export const k=x+1\",\"/b.js\":\"import d,{x,inc as up,k} from './a.js';up();print(x,d,k);up();print(x)\"};fetchModule=(u,n)=>loaded(n,files[u]);runModule('import \"/b.js\";print(\"main\")',\"/m.js\").then(()=>print(\"done\"));0","= 0",null,["2 7 2","3","main","done"]],
  ["files={\"/a.js\":\"import {b} from './b.js';export function a(){return 'a'+b()}export let late=1\",\"/b.js\":\"import * as A from './a.js';export function b(){return 'b'}export function c(){return A.a()+Object.keys(A)+A[Symbol.toStringTag]}export * from './c.js';export * as C from './c.js'\",\"/c.js\":\"export const z=26,default_=1;export default 5\"};fetchModule=(u,n)=>queueMicrotask(()=>loaded(n,files[u]));runModule('import {c,z,C} from \"./b.js\";print(c(),z,C.default,Object.keys(C))',\"/m.js\");0","= 0",null,["aba,lateModule 26 5 default,default_,z"]],
  ["files={\"/d/a.js\":\"export default function(){return import.meta.url+typeof this}export const n=(class{}).name;print(import.meta.resolve('../x.js'),import.meta.resolve('./y/../z.js'))\"};fetchModule=(u,n)=>loaded(n,files[u]);runModule('import f,{n} from \"./d/a.js\";print(f(),f.name,this,typeof x,n===\"\")',\"/m.js\");0","= 0",null,["/x.js /d/z.js","/d/a.jsundefined default undefined undefined true"]],
  ["files={\"/a.js\":\"export let v=0;await null;v=1\",\"/bad.js\":\"export {nope} from './a.js'\",\"/thr.js\":\"throw new RangeError('x')\"};fetchModule=(u,n)=>u in files?loaded(n,files[u]):notLoaded(n,\"404\");const say=x=>e=>print(x,e.name);runModule('import {v} from \"./a.js\";print(\"v\",v)',\"/m.js\");runModule('import \"./bad.js\"',\"/m2.js\").catch(say(2));runModule('import \"./none.js\"',\"/m3.js\").catch(say(3));runModule('let x=;',\"/m4.js\").catch(say(4));runModule('import \"./thr.js\"',\"/m5.js\").catch(say(5));runModule('import \"./thr.js\"',\"/m6.js\").catch(say(6));import(\"/a.js\").then(m=>print(\"dyn\",m.v,Object.isFrozen(m),Object.isExtensible(m)));import(\"nope\").catch(say(7));0","= 0",null,null],
  ["files={\"/a.js\":\"export const one=1;export let two=()=>one+1;let hid=5;export{hid as five,hid as 'a b'};export class K{static k=3}\"};fetchModule=(u,n)=>loaded(n,files[u]);import(\"/a.js\").then(m=>{print(m.one,m.two(),m.five,m[\"a b\"],m.K.k,JSON.stringify(Object.getOwnPropertyDescriptor(m,\"one\")));try{m.one=2}catch(e){print(e.name)}});0","= 0",null,null],
  ["typeof import.meta","! SyntaxError"],["export let x=1","! SyntaxError"],["import(\"/x.js\").catch(e=>print(e.name));0","= 0",null,["TypeError"]],
  ["Promise.all([import(\"data:text/javascript,export%20default%2042\"),import(\"data:text/javascript;base64,ZXhwb3J0IGRlZmF1bHQgJ8O8Jys3\"),import(\"data:,x(\").catch(e=>e.name)]).then(([a,b,c])=>print(\"\"+a.default+b.default.charCodeAt(0)+b.default.slice(1)+c));0","= 0",null,["422527SyntaxError"]],
  ["files={\"/a.js\":\"import {x} from './a.js';export let y=x;export {y as x}\"};fetchModule=(u,n)=>loaded(n,files[u]);import(\"/a.js\").catch(e=>print(e.name));0","= 0",null,["ReferenceError"]],
  ["files={\"/a.js\":\"export var w;export function f(){return w}w=4;import {z} from './b.js';export {z}\",\"/b.js\":\"import {f} from './a.js';export let z=f();\"};fetchModule=(u,n)=>loaded(n,files[u]);import(\"/a.js\").then(m=>print(m.f(),m.z),e=>print(e.name));0","= 0",null,["4 undefined"]],
  ['/*big*/let a=0;' + 'a+=1;'.repeat(12000) + 'function g(){return a}g()', '= 12000'], ['/*big*/(function(){var a=0;' + 'if(a>=0)a+=1;\n'.repeat(9000) + 'return a})()', '= 9000'],
  ['/*big*/async function*f(){let a=0;' + 'a+=await 1;yield a;'.repeat(1000) + '}let s=0;(async()=>{for await(const x of f())s+=x;print(s)})();0', '= 0', undefined, ['500500']],
  ['let handle, seen=0;function child(x){if(x<0)throw RangeError("negative");seen++;return x+3}handle=keep(child);function bridge(x){try{return callkept(handle,x)}finally{seen++}}let sum=0;for(let i=0;i<80;i++)sum+=bridge(i);const e=bridge(-1);[sum,seen,e,bridge(7)].join()', '= 3400,161,RangeError: negative,10'],
  ['let handle;function next(n){return n?callkept(handle,n-1):9}handle=keep(next);const stopped=callkept(handle,100000);[typeof stopped,String(stopped).includes("Maximum call stack size exceeded"),callkept(handle,3)].join()', '= string,true,9'],
].map(([src, end, lost, out], i) => ({ name: 'host ' + i, src, lost, want: out === null ? null : { out: out || [], end } }));
// The data: how many, the number of the first, then for each its length and text. The last cell of each: 0
const WORDS = `40000 CONSTANT GAP   VARIABLE MEM   2000000 CONSTANT MEM#   VARIABLE ROOM-NOW
: SUM ( a n -- n ) 2 RSHIFT 0 SWAP FOR OVER @ XOR DUP 5 LSHIFT + SWAP 4 + SWAP NEXT NIP ;
: OUTSIDE ( -- n ) MEM @ GAP - GAP SUM MEM @ ROOM-NOW @ + GAP SUM XOR HERE GAP SUM XOR ;
: CASE1 ( n a u -- ) OVER 1+ C@ 2A = 2PICK 2 + C@ 62 = AND IF MEM# 1 LSHIFT ELSE MEM# THEN ROOM-NOW !   \\ /*big*/ ones get twice the room
  ROT 1 EMIT . CR  MEM @ ROOM-NOW @ JS-OPEN  STRESSED STRESS !  STEPPED GC-STEPS !  CASE-LIMIT JS-LIMIT
  HOST-THINGS HERE >R OUTSIDE >R  JS-RUN JS-JOBS 2 EMIT IF JS> ." = " ELSE JS> ." ! " THEN JS-SAY CR
  OUTSIDE R> = 0= IF 3 EMIT ." outside!" CR THEN  HERE R> = 0= IF 3 EMIT ." HERE!" CR THEN ;
: CASE ( n a u -- ) >R >R 5A5A5A SWAP R> R> CASE1 5A5A5A = 0= IF 3 EMIT ." stack!" CR THEN ;
: CASES ( -- ) DATA 4 + @ DATA @ 0 BEGIN 2DUP > WHILE DUP 2 LSHIFT DATA + 8 + @ DATA + 3PICK 2PICK + SWAP DUP 4 + SWAP @ >R >R >R 2DUP R> R> R> CASE 2DROP 1+ REPEAT ;
`;
async function run(cpu, cases, limit = 5000) { // -> of each: { out, end } or { dead }
  const res = []; let from = 0;
  while (from < cases.length) {
    const part = cases.slice(from, from + 400), bufs = part.map(c => Buffer.from(c, 'utf8')), head = Buffer.alloc(8 + 4 * part.length); let at = head.length;
    head.writeUInt32LE(part.length, 0); head.writeUInt32LE(from, 4);
    const body = bufs.map((b, i) => { head.writeUInt32LE(at, 8 + 4 * i); const n = (b.length + 8) & ~3, r = Buffer.alloc(4 + n); r.writeUInt32LE(b.length); b.copy(r, 4); at += r.length; return r; });
    let cur = null; const base = from;
    const mem = 0x800000, data = Buffer.concat([head, ...body]); if (data.length > mem - 0x40000) throw Error('too much for one go');
    const space = cpu.startsWith('phone=') ? '800000' : 'DATA 800000 +';
    const out = await boot(cpu, `${stress.toString(16)} CONSTANT STRESSED ${(steps >>> 0).toString(16)} CONSTANT STEPPED${barrier === '0' ? ' 1 NO-BARRIER !' : ''}\n` + `${limit.toString(16)} CONSTANT CASE-LIMIT\n` + HOSTWORDS + WORDS.replace(': CASE1', `${space} MEM !\n: CASE1`) + 'CASES', data, s => {
      if (s[0] === '\x01') { cur = res[base + parseInt(s.slice(1), 16) - base] = { out: [] }; from = Math.max(from, parseInt(s.slice(1), 16)); return; }
      if (!cur) return;
      if (s[0] === '\x04') { (cur.lost ||= []).push(s.slice(1)); return; }
      if (s.includes('\x02')) { const i = s.indexOf('\x02'); if (i) cur.out.push(s.slice(0, i)); cur.end = s.slice(i + 1); } else if (s[0] === '\x03') cur.bad = s.slice(1); else if (cur.end !== undefined && !cur.bad) cur.end += '\n' + s; else cur.out.push(s);
    });
    if (!cur) throw Error(cpu + ' did not start:\n' + out.slice(-600));
    if (res[from].end === undefined) res[from].dead = out.slice(-300); from++;                 // this one ended it: go on behind it
  }
  return res;
}
const realm = print => { const c = vm.createContext({}, { microtaskMode: 'afterEvaluate' }); // print has to be of the same realm, or V8 puts its jobs elsewhere
  vm.runInContext('(p=>{globalThis.print=(...a)=>{p(...a)};globalThis.console={log:print};globalThis.queueMicrotask=function queueMicrotask(f){if(typeof f!="function")throw new TypeError;Promise.resolve().then(f)}})', c)(print); return c; };
const node = src => { // what node says
  const out = [], show = x => typeof x === 'symbol' ? x.toString() : String(x), print = (...a) => { out.push(...a.map(show).join(' ').split('\n')); }; let end;
  try { end = '= ' + (x => typeof x === 'object' || typeof x === 'function' ? x === null ? 'null' : '[' + typeof x + ']' : show(x))(vm.runInContext(src, realm(print), { timeout: 5000 })); } catch (e) { end = '! ' + (e && e.name && e.message !== undefined ? e.name : show(e)); }
  return { out: out.map(s => s.replace(/[^\0-\x7f]/g, '?')), end: end.replace(/[^\0-\x7f]/g, '?') };
};
const OWN = require('./js262-own.js'), LIB = require('./js262-lib.js'), ANY = [...OWN, ...LIB];
module.exports = { boot, run, node, OWN, LIB };
if (require.main === module) (async () => {
  let failed = 0; const say = (cpu, what, good, of, bad) => { console.log(good === of ? 'ok  ' : 'FAIL', cpu, what + ':', good, 'of', of); failed |= good !== of;
    for (const b of bad.slice(0, verbose ? 1e9 : 5)) console.log('   ', b); };
  let seed = +opt('seed', 7); const rnd = n => (seed = Math.imul(seed ^ seed >>> 15, 0x2c1b3c6d) + 0x9e3779b9 | 0, (seed >>> 5) % n);
  const sets = [];
  const none = !dirs.length && !damage && !fuzz && !['own', 'lib', 'host'].some(x => args.includes(x)), some = (name, list) => sets.push({ name, cases: list.map((src, i) => ({ name: `${name} ${i}`, src, want: node(src) })) });
  if (none || args.includes('own')) some('own', OWN);
  if (none || args.includes('lib')) some('lib', LIB);
  if (fuzz) { const list = Array.from({ length: fuzz }, () => require('./js262-fuzz.js')(rnd)); sets.push({ name: 'fuzz', cases: list.map((src, i) => ({ name: 'fuzz ' + i, src, want: node(src) })) }); }
  if (none || args.includes('host')) sets.push({ name: 'host', cases: HOSTS });
  for (const d of dirs) {
    if (!fs.existsSync(d)) { console.log('no folder', d + ': its cases were not run'); failed = 1; continue; }
    const all = [], walk = p => { for (const n of fs.readdirSync(p).sort()) { const f = path.join(p, n); if (fs.statSync(f).isDirectory()) n[0] === '.' || n === 'harness' || walk(f); else if (/\.js$/.test(n) && !/_FIXTURE/.test(n)) all.push(f); } }; walk(d);
    const cases = []; let left = 0;
    for (const f of all) {
      const src = fs.readFileSync(f, 'utf8'), name = path.relative(d, f), exp = f.replace(/js$/, 'expected');
      if (fs.existsSync(exp)) { cases.push({ name, src, want: { out: fs.readFileSync(exp, 'utf8').replace(/\n$/, '').split('\n').map(s => s.replace(/[^\0-\x7f]/gu, c => '?'.repeat(c.length))), end: null } }); continue; }
      const meta = src.match(/\/\*---([^]*?)---\*\//)?.[1]; if (!meta) { left++; continue; }
      const list = k => (meta.match(RegExp(`${k}:\\s*\\[([^\\]]*)`))?.[1] || '').split(',').map(s => s.trim()).filter(Boolean), flags = list('flags'), neg = meta.match(/negative:[^]*?type:\s*(\S+)/)?.[1];
      if (flags.includes('module')) { left++; continue; }
      let h = path.dirname(path.resolve(f)); while (h !== '/' && !fs.existsSync(h + '/harness/assert.js')) h = path.dirname(h);
      if (h === '/') { console.log('no harness folder for', d); failed = 1; break; }
      const pre = flags.includes('raw') ? '' : ['assert.js', 'sta.js', ...flags.includes('async') ? ['doneprintHandle.js'] : [], ...list('includes')].map(n => fs.readFileSync(`${h}/harness/${n}`, 'utf8')).join('\n') + '\n';
      cases.push({ name, src: (flags.includes('onlyStrict') ? '"use strict";\n' : '') + pre + src, neg, async: flags.includes('async') });
    }
    console.log(d + ':', cases.length, 'cases,', left, 'left out (modules, or no test)'); sets.push({ name: path.basename(d), cases });
  }
  for (const s of sets) { s.cases = s.cases.filter(c => c.name.includes(only)); for (const cpu of cpus) {
    // The DOM runner gives a slower emulated machine four times the script budget. Host memory exhaustion needs additional time.
    // Keep deadline assertions at five seconds.
    const emulated = (cpu === 'x86' && process.arch === 'arm64') || (cpu === 'arm' && !nativeArm);
    const slow = emulated && ['lib', 'host'].includes(s.name);
    const limit = +opt('limit', slow ? (s.name === 'host' ? 30000 : 20000) : 5000);
    if (!Number.isInteger(limit) || limit < 1 || limit > 0x7fffffff) throw Error('bad limit in milliseconds');
    const r = [], bad = [], regular = [], timed = [];
    s.cases.forEach((c, i) => {
      const stops = c.want?.end === '! the script was stopped' || c.lost?.includes('the script was stopped');
      (limit !== 5000 && stops ? timed : regular).push(i);
    });
    for (const [ms, ids] of [[limit, regular], [5000, timed]]) {
      const got = await run(cpu, ids.map(i => s.cases[i].src), ms);
      ids.forEach((id, i) => { r[id] = got[i]; });
    }
    s.cases.forEach((c, i) => { const g = r[i], head = s => s.replace(/^! (\w+): [^]*/, '! $1'); let why;
      if (g.dead) why = 'dead: ' + JSON.stringify(g.dead); else if (g.bad) why = g.bad; else if (c.lost && c.lost !== (g.lost || []).join()) why = g.lost + ', not ' + c.lost;
      else if (/nested too deep|this function is too long/.test(g.end) && c.src.length > 2000 && !c.src.startsWith('/*big*/') && c.want.end !== null) {}     // node's limit is another one
      else if (c.want) { const end = head(g.end).replace(/^= (\[object .*|function[^]*|class[^]*|[^]*=>[^]*)$/, '= [thing]'), want = (c.want.end || '').replace(/^= \[(object|function)\]$/, '= [thing]');
        if (g.out.join('\n') !== c.want.out.join('\n')) { const k = c.want.out.findIndex((l, i) => l !== g.out[i]); why = `line ${k < 0 ? c.want.out.length : k}: ${JSON.stringify(g.out[k < 0 ? c.want.out.length : k])}, not ${JSON.stringify(c.want.out[k])}` + (g.end[0] === '!' ? ' ' + g.end : ''); }
        else if (c.want.end === null ? 0 : end !== want && end !== '= [thing]' && want !== '= [thing]') why = `${g.end}, not ${c.want.end}`; }
      else if (c.neg ? !g.end.startsWith('! ' + c.neg) : g.end[0] !== '=' || c.async && !g.out.includes('Test262:AsyncTestComplete')) why = g.end + ' ' + (c.async ? g.out.join('|') : '');
      if (why) bad.push(c.name + ' -> ' + why.slice(0, 300)); });
    say(cpu, s.name + (limit === 5000 ? '' : ' limit=' + limit) + (stress ? ' stress' : '') + (steps >= 0 ? ' steps=' + steps : '') + (barrier === '0' ? ' NO BARRIER' : ''), s.cases.length - bad.length, s.cases.length, bad);
  } }
  if (damage) { const pick = a => a[rnd(a.length)];
    const hurt = () => { let s = pick(ANY); for (let k = 1 + rnd(4); k--;) { const a = rnd(s.length + 1), b = Math.min(s.length, a + rnd(12)), t = pick(ANY), c = rnd(t.length + 1);
      s = [() => s.slice(0, a) + s.slice(b), () => s.slice(0, a) + t.slice(c, c + rnd(60)) + s.slice(b), () => s.slice(0, a), () => s.slice(0, a) + pick(['(', '{', '[', '`', '"', '/', ')', '}', ']', '=>', '...', '\\', '\0', '\uffff', '1e999', '-1', 'null', 'this', 'super', 'return ', ';']) + s.slice(b), () => s.slice(0, a) + s.slice(a, b).repeat(2 + rnd(30)) + s.slice(b)][rnd(5)](); } return s; };
    const list = Array.from({ length: damage }, hurt);
    let first; for (const cpu of cpus) { const r = await run(cpu, list), bad = r.flatMap((g, i) => g.dead || g.bad ? [`${g.bad || JSON.stringify(g.dead.slice(-160))} from ${JSON.stringify(list[i]).slice(0, 2000)}`] : []); say(cpu, 'damaged scripts that do no damage', damage - bad.length, damage, bad);
      if (!first) { first = r; continue; }                 // and all machines have to say the same
      const text = g => g.out + '\n' + g.end, other = r.flatMap((g, i) => g.dead || first[i].dead || /stopped|call stack|nested too deep|too long/.test(text(g) + text(first[i])) || /random|Date|now/.test(list[i]) || text(g) === text(first[i]) ? [] : [`${JSON.stringify(text(g)).slice(0, 200)}, not ${JSON.stringify(text(first[i])).slice(0, 200)} from ${JSON.stringify(list[i]).slice(0, 900)}`]);
      say(cpu, 'damaged scripts as on ' + cpus[0], damage - other.length, damage, other); } }
  process.exit(failed);
})().catch(e => { console.error(e); process.exit(1); });
