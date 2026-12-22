// Touch every Paper lab control and action with the actual driver in the JS VM.
// The shared KUI fixture already exercises a small FBInk/eips trial in Linux32.
const events = [], lines = [], expected = [];
let updates = 4;
const geometries = [[586,880,64,64],[16,936,1200,46],[0,824,1236,824],[0,0,1236,1648]];
const waves = [1,6,3,4,2,257];
const add = (backend,wave,mode,size,count) => expected.push({backend,wave,mode,region:geometries[size],count});
add(2,2,1,1,1); // Shared smoke test
add(1,1,0,0,2);
add(1,2,1,3,1);
function event(type,code,value) {
  const b=Buffer.alloc(16);
  b.writeUInt16LE(type,8); b.writeUInt16LE(code,10); b.writeInt32LE(value,12);
  events.push(b);
}
function touch(x,y,check) {
  event(3,47,0); event(3,57,1); event(3,53,x); event(3,54,y); event(0,0,0);
  event(3,57,-1); event(0,0,0);
  lines.push(`UI-BEFORE UI-ONCE UI-ONCE ${check} UI-TEST`);
}
function pick(index,y,columns,variable,value=index) {
  touch(Math.floor(32+(index+0.5)*1176/columns),y,`${variable} @ ${value} =`);
}
function backend(n) {pick(n,200,3,'PLAB-BACKEND');}
function wave(n) {pick(n,285,6,'PLAB-WAVE');}
function flash(n) {pick(n,370,4,'PLAB-FLASH');}
function wait(n) {pick(n+2,370,4,'PLAB-WAIT',n);}
function size(n) {pick(n,455,4,'PLAB-SIZE');}
function action(id,n) {
  if(id===9) touch(1060,90,`PLAB-ACTION @ 9 = PLAB-LEFT @ ${n} = AND`);
  else touch(32+196+(id%3)*392,550+88*Math.floor(id/3),`PLAB-ACTION @ ${id} = PLAB-LEFT @ ${n} = AND`);
}
function runAction(b,w,m,s,id,n) {
  action(id,n);
  add(b,w,m,s,n);
  updates+=n;
  lines.push(`PLAB-TEST-RUN PLAB-LEFT @ 0= PLAB-COUNT @ ${updates} = AND PLAB-FAIL @ 0= AND UI-TEST`);
}
lines.push('0 UI-EXIT !');
touch(900,1460,'UI-PAGE @ 10 =');
lines.push(': PLAB-TEST-RUN BEGIN PLAB-LEFT @ WHILE UI-TICK UI-FLUSH REPEAT ;');
for(const b of [0,1,2]) {
  backend(b); wave(0); flash(0); wait(0); size(0);
  runAction(b,1,0,0,0,2);
  if(b===0) lines.push('PLAB-LAST @ KDRV-LAB-SEND-MS @ = KDRV-LAB-SUB-MS @ 7 < 0= AND KDRV-LAB-DONE-MS @ 11 < 0= AND UI-TEST');
  wave(2); size(1); wait(1); runAction(b,3,0,1,1,1);
  wave(3); size(2); flash(1); runAction(b,4,1,2,2,1);
  wave(1); size(0); flash(0); runAction(b,6,0,0,3,1);
  if(b===0) lines.push('586 880 UI-PAINTED 0= 594 880 UI-PAINTED 255 = AND UI-TEST');
  wave(5); size(3); runAction(b,257,0,3,4,1);
  wave(4); flash(1); runAction(b,2,1,3,5,1);
  size(0); runAction(b,1,0,0,6,100);
  if(b===0) lines.push('PLAB-GHOST @ 100 = UI-TEST');
  size(1); runAction(b,1,0,1,7,40);
  wave(1); size(0); flash(0); runAction(b,6,0,0,8,20);
  if(b===0) lines.push('PLAB-GHOST @ 160 = UI-TEST');
  runAction(1,2,1,3,9,1);
  lines.push('PLAB-BACKEND @ 1 = PLAB-GHOST @ 0= AND UI-TEST');
}
// A direct completion error, then a simulated fresh session with a slow wait.
backend(0); wave(0); size(0); flash(0); wait(1);
lines.push('PLAB-FAIL-IOCTL PLAB-CLEAR-STRIP');
action(0,2); add(0,1,0,0,1); updates++;
lines.push(`PLAB-TEST-RUN PLAB-COUNT @ ${updates} = PLAB-BACKEND @ 1 = AND PLAB-FAIL @ 1 = AND KDRV-LAB-LOCK @ 1 = AND KDRV-LAB-DONE-RC @ -5 = AND UI-TEST`);
lines.push('PLAB-STRIP-ERROR');
touch(200,200,'PLAB-BACKEND @ 1 ='); // quarantine persists
runAction(1,2,1,3,9,1);
lines.push('0 KDRV-LAB-LOCK ! PLAB-SLOW-IOCTL PLAB-CLEAR-STRIP'); // new driver session in recorder only
backend(0);
action(0,2); add(0,1,0,0,1); updates++;
lines.push(`PLAB-TEST-RUN PLAB-COUNT @ ${updates} = PLAB-BACKEND @ 1 = AND PLAB-FAIL @ 1 = AND KDRV-LAB-LOCK @ 1 = AND KDRV-LAB-DONE-MS @ 2000 > AND KDRV-LAB-SLOW @ AND UI-TEST`);
lines.push('PLAB-STRIP-SLOW');
backend(2);
lines.push('PLAB-SLOW-PROCESS PLAB-CLEAR-STRIP');
action(0,2); add(2,1,0,0,1); updates++;
lines.push(`PLAB-TEST-RUN PLAB-COUNT @ ${updates} = PLAB-BACKEND @ 1 = AND PLAB-FAIL @ 1 = AND PLAB-LAST @ 2000 > AND KDRV-LAB-SLOW @ AND UI-TEST`);
lines.push('PLAB-STRIP-SLOW');
lines.push('PLAB-VERIFY');
touch(120,90,'UI-PAGE @ 0=');
module.exports={events:Buffer.concat(events),lines,expected,count:lines.filter(l=>l.endsWith(' UI-TEST')).length,updates};
