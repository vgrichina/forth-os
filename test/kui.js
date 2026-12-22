#!/usr/bin/env node
// Kernel-free Forth widget regression, using the JS VM and a byte framebuffer.
// Linux32's test uses the same event stream and assertions on the real driver.
const fs = require('fs'), {execFileSync: run} = require('child_process');
const {events, lines, count} = require('./kui-fixture');
const lab = require('./plab-fixture');
const write = (name, text) => (fs.writeFileSync(name, text), name);
const paper = fs.readFileSync('forth/paper.fth','utf8');
const labDriver = paper.slice(paper.indexOf('60 BUFFER UPDATE'),paper.indexOf('VARIABLE SEND')) +
  'VARIABLE SEND VARIABLE FB-FD\n' +
  paper.slice(paper.indexOf('CREATE EIPS-NAME'),paper.indexOf('VARIABLE STATUS')) +
  `CODE LAB-COPY y h -- {const at=8388608+y*1248; B.copyWithin(at+2097152,at,at+h*1248);} ;
: FB-SYNC UPDATE @ UPDATE C + @ LAB-COPY ;
` + paper.slice(paper.indexOf('4 BUFFER KDRV-SUBMISSION'),paper.indexOf(': PAPER-REGION?'));
const request = paper.slice(paper.indexOf(': PAPER-REGION?'),paper.indexOf('14 BUFFER PEN')) + `
: PAPER-REQUEST DUP UI-REQ-MODE ! >R >R DUP UI-REQ-ROW ! R> R>
  UI-PIPE @ IF PAPER-REQUEST ELSE UI-REQUEST THEN ;
`;
const stub = `DECIMAL
VARIABLE FB  8388608 FB ! VARIABLE STRIDE 1248 STRIDE !
VARIABLE IDLE VARIABLE KDRV-MAP-SHARED
VARIABLE TOUCH-FD
VARIABLE UI-REQ-ROW
: UI-REQ-FIRST UI-REQ-ROW @ ;
VARIABLE PAPER-POINTER VARIABLE PAPER-POINTER-PAINTED
VARIABLE UI-PIPE
VARIABLE UI-REQ-MODE
: UI-REQ-WAVE UI-REQ-MODE @ ;
VARIABLE CONTACT VARIABLE PAPER-FINGER-DOWN VARIABLE DOWN VARIABLE TX VARIABLE TY
16 BUFFER EV
: INVALIDATE ;
CODE MS n -- ;
CODE TICKS -- (performance.now()+(J.labTime||0))|0 ;
: PTR ;
: PAPER-ERROR ERROR ;
CODE SYS3 const nr=pop(); pop(); pop(); pop(); push(nr===20?123:0); ;
CODE IOCTL const a=pop(),req=pop(); pop(); const n=(req>>>16)&0x3fff;
  (J.labEvents||=[]).push({req:req>>>0,bytes:Array.from(B.slice(a,a+n))});
  J.labTime=(J.labTime||0)+(req===0x4060462e?3:req===0x40044637?7:11);
  if(req===(0xc008462f|0)&&J.labFail===2) J.labTime+=2001;
  push(req===(0xc008462f|0)&&J.labFail===1?-5:0); ;
CODE PAPER-EXEC name argv -- 0 {const z=a=>String.fromCharCode(...B.slice(a,B.indexOf(0,a)));const args=[];for(let a=argv;at(a);a+=4) args.push(z(at(a))); if(args[0]!==z(name)) throw Error("lab argv"); (J.labEvents||=[]).push({args}); if(J.labFail===3) J.labTime=(J.labTime||0)+2001;} ;
CODE UI-REQUEST first count wave -- { const at=8388608+(16+first*46)*1248; if(first<0||count<1||first+count>35) throw Error("UI region"); B.copyWithin(at+2097152,at,at+count*46*1248); Atomics.wait(M,0,0,wave===2?5:2); } ;

CODE READ const n=pop(),a=pop(); pop(); const v=J.events.subarray(J.pos,J.pos+n); B.set(v,a); J.pos+=v.length; push(v.length); ;
CODE UI-EVENTS J.events=Uint8Array.from([${[...Buffer.concat([events,lab.events])]}]); J.pos=0; ;
UI-EVENTS
CODE PLAB-INK a n x y -- {if(J.strip&&y>=1096&&y<1626) J.strip.push({x,y,text:String.fromCharCode(...B.slice(a,a+n))});} ;
CODE PLAB-CLEAR-STRIP J.strip=[]; ;
CODE PLAB-FAIL-IOCTL J.labFail=1; ;
CODE PLAB-SLOW-IOCTL J.labFail=2; ;
CODE PLAB-SLOW-PROCESS J.labFail=3; ;
CODE PLAB-STRIP-ERROR {const rows=J.strip.map(e=>e.text); for(const t of ['Backend ','FBINK','RC hex ','FFFFFFFB','ERROR -> FBINK','DIRECT locked']) if(!rows.some(s=>s.includes(t))) throw Error('missing Paper lab strip text '+t); for(let y=1360;y<=1540;y+=36) if(!J.strip.some(e=>e.y===y&&e.text.length===72)) throw Error('missing Paper lab log row '+y); } ;
CODE PLAB-STRIP-SLOW {if(!J.strip.some(e=>e.text.includes('WAIT >2s -> FBINK'))) throw Error('missing slow-wait log text');} ;
CODE UI-PIPE-RESET J.labEvents=[]; J.labFail=0; ;
CODE UI-PIPE-VERIFY {
  const want=[];
  const send=(m,y,h)=>{
    want.push([0x4060462e,m,y,h,6,2],[0x40044637,m]);
  };
  const done=m=>want.push([0xc008462f,m]);
  send(1,1120,138); done(1); send(2,1120,138); send(3,982,138);
  done(2); send(4,1120,138); done(4); send(5,1120,138); done(3); send(6,982,138);
  done(5); send(7,1120,138); done(7); send(8,1120,138); done(6); send(9,982,138);
  done(8); done(9);
  const got=J.labEvents.map(({req,bytes})=>{
    const d=new DataView(Uint8Array.from(bytes).buffer), u=o=>d.getUint32(o,true);
    return req===0x4060462e?[req,u(24),u(0),u(12),u(16),u(32)]:[req,u(0)];
  });
  if(JSON.stringify(got)!==JSON.stringify(want)) throw Error('KUI typing sequence '+JSON.stringify(got));
} ;
CODE PLAB-VERIFY {
  const cases=${JSON.stringify(lab.expected)}, want=[]; let marker=0,seeded=false;
  for(const {backend,wave,mode,region,count} of cases) for(let i=0;i<count;i++) {
    if(backend===0&&!seeded) {marker=123;seeded=true;} marker++;
    const [x,y,w,h]=region;
    if(backend===0) {
      const bytes=new Uint8Array(96),d=new DataView(bytes.buffer);
      [y,x,w,h,wave,mode,marker,0x1000,wave===6?2:0].forEach((v,j)=>d.setUint32(j*4,v,true));
      d.setUint32(0x50,wave===4?4:1,true); d.setUint32(0x54,wave===4?4:2,true);
      want.push({req:0x4060462e,bytes:[...bytes]},{req:0x40044637,bytes:[...bytes.slice(24,28)]},{req:0xc008462f,bytes:[...bytes.slice(24,28),0,0,0,0]});
    } else if(backend===1) {
      const label=({1:'DU',2:'GC16',3:'GL16',4:'REAGL',6:'A2',257:'AUTO'})[wave];
      want.push({args:['/mnt/us/libkh/bin/fbink','-q','-s','top='+y+',left='+x+',width='+w+',height='+h,'-W',label,...(mode?['-f']:[]),'-w']});
    } else want.push({args:['/usr/sbin/eips',...(mode?['-f']:[]),'']});
  }
  const got=J.labEvents;
  if(got.length!==want.length) throw Error('Paper lab request count '+got.length+' != '+want.length);
  for(let i=0;i<want.length;i++) if(JSON.stringify(got[i])!==JSON.stringify(want[i])) throw Error('Paper lab request '+i+' expected '+JSON.stringify(want[i])+' got '+JSON.stringify(got[i]));
  J.out=(J.out||'')+'Paper lab '+cases.reduce((n,c)=>n+c.count,0)+' updates; '+got.length+' exact ioctl/argv records passed'+String.fromCharCode(10); J.flush();
} ;
`;
// The real event decoder, native span replaced by the JS byte fill equivalent.
const evdev = fs.readFileSync('forth/evdev.fth','utf8').match(/: ABS-EVENT[^]*?(?=: KEY-FEEDBACK)/)[0];
const ui = fs.readFileSync('disk/sys/kui.fth','utf8').replace(/^CODE UI-SPAN .*$/m,
  'CODE UI-SPAN grey a n -- { B.fill(grey,a,a+n) } ;')
  .replace(/^CODE UI-INVERT-SPAN .*$/m, 'CODE UI-INVERT-SPAN a n -- { for(let i=a;i<a+n;i++) B[i]^=255; } ;')
  .replace(': UI-TEXT ( a n -- ) FOR', ': UI-TEXT ( a n -- ) 2DUP UI-TX @ UI-TY @ PLAB-INK FOR')
  .replace(/^: UI-CLOCK@ .*$/m, ': UI-CLOCK@ 43210 ;')
  .replace(/: UI-READ[^]*?(?=: UI-VALUE)/, `CODE UI-MOCK-READ const n=pop(),a=pop(),dest=pop(); const path=String.fromCharCode(...B.slice(a,a+n)), data=({ '/proc/meminfo':'MemTotal: 10000 kB\\nMemFree: 7000 kB\\n', '/proc/uptime':'123.45 0.0\\n', '/sys/class/power_supply/battery/capacity':'73\\n', '/sys/class/power_supply/battery/status':'Charging\\n', '/sys/class/net/wlan0/flags':'0x1003\\n', '/sys/class/rfkill/rfkill0/type':'wlan\\n', '/sys/class/rfkill/rfkill0/state':'1\\n', '/sys/class/backlight/backlight/brightness':'14\\n' })[path]||''; B.set(Array.from(data,c=>c.charCodeAt(0)),dest); push(data.length); ;
: UI-READ UI-DATA ROT ROT UI-MOCK-READ ;\n`);
const test = `DECIMAL
: UI-PAINTED UI-PIX 2097152 + C@ ;
${require('./kui-fixture').checks}
: UI-TEST 1 UI-TESTS +! 0= IF UI-TESTS @ . S" UI test" ERROR THEN SP@ S0 = 0= IF UI-TESTS @ . S" UI stack" ERROR THEN ;
${lines.concat(lab.lines).join('\n')}
UI-TESTS @ . ." KUI tests passed" CR
UI-COUNT @ . UI-MS @ . UI-TOTAL @ . ." updates, last ms, total ms" CR
: UI-PIPE-TAP TX ! 1180 TY ! 1 DOWN ! UI-FINGER 0 DOWN ! UI-FINGER ;
: UI-PIPE-WORD
  UI-START 1 UI-GO UI-FLUSH 0 UI-LEN ! 1 UI-EDIT ! UI-KEYBOARD UI-SET-TEXT UI-FLUSH
  0 KDRV-LAB-LOCK ! DIRECT 0 MARKER ! UI-PIPE-RESET 1 UI-PIPE !
  70 UI-PIPE-TAP 190 UI-PIPE-TAP 310 UI-PIPE-TAP
  UI-LEN @ 3 = UI-NAME C@ 113 = AND UI-NAME 1+ C@ 119 = AND UI-NAME 2 + C@ 101 = AND UI-TEST
  KDRV-DRAIN UI-PIPE-VERIFY ." 27 KUI typing ioctl records passed" CR ;
UI-PIPE-WORD BYE
`;
run('node', ['tools/cross.js','build/kui-test.img', ...'core boot js lang'.split(' ').map(f => `forth/${f}.fth`),
  'web-os/host.fth','forth/text.fth','forth/font.fth','web-os/screen.fth','forth/console.fth',
  write('build/kui-stub.fth', stub), write('build/kuidrv.fth', 'HEX\n' + labDriver + request + evdev),
  write('build/kui-js.fth', '0 VP !\n' + ui), write('build/kuichk.fth', test)]);
const result = require('child_process').spawnSync('node', ['vm/js.js','build/kui-test.img'], {input:'', timeout:60000, encoding:'utf8'});
console.log(result.stdout || '');
if (result.stderr) console.error(result.stderr);
if (result.error) throw result.error;
if (result.status || !result.stdout.includes(`${count+lab.count} KUI tests passed`) || !result.stdout.includes("27 KUI typing ioctl records passed")) throw Error('KUI failed');

const timing = result.stdout.match(/(\d+) (\d+) (\d+) (\d+) (\d+) KUI timing ms/);
if (!timing || timing.slice(1).some((n,i) => Number(n) < [2,20,2,5,25][i]))
  throw Error('Missing measured refresh delays');
