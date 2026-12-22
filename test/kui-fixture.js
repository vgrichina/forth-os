// Shared touch frames and assertions for Linux32 and the JS framebuffer stand-in.
const events = [], lines = [];
function event(type, code, value) {
  const b = Buffer.alloc(16);
  b.writeUInt16LE(type, 8); b.writeUInt16LE(code, 10); b.writeInt32LE(value, 12);
  events.push(b);
}
function point(x, y) {
  event(3, 53, x); event(3, 54, y); event(0, 0, 0);
}
function touch(x, y, check, move, refresh = true) {
  event(3, 47, 0); event(3, 57, 1); point(x, y);
  const burst = move && Array.isArray(move[0]);
  if (burst) move.forEach(p => point(...p));
  else if (move) point(...move);
  event(3, 57, -1); event(0, 0, 0);
  lines.push(`UI-BEFORE UI-ONCE ${burst ? 'UI-BURST' : move ? 'UI-ONCE UI-ONCE' : 'UI-ONCE'} ${check}${!refresh || check === 'UI-EXIT @ 1 =' ? '' : ` ${move ? 2 : 1} UI-UPDATED AND`} UI-TEST`);
}
const pixel = (x, y, grey) => `${x} ${y} UI-PAINTED ${grey} =`;
lines.push(`UI-START ${pixel(32, 220, 0)} UI-LAST-WAVE @ 2 = AND UI-TEST`);
touch(300, 330, `UI-PAGE @ 1 = ${pixel(408, 196, 0)} AND`);
touch(450, 250, `UI-CONTRAST @ 0= ${pixel(424, 220, 255)} AND`);
touch(1050, 250, `UI-PLAY @ 0= ${pixel(1000, 220, 255)} AND`);
touch(1050, 250, `UI-PLAY @ 0= 0=`);
touch(300, 450, `UI-LEVEL @ 80 =`, [950, 450]);
touch(900, 640, `UI-SIZE @ 1 = ${pixel(640, 590, 0)} AND`);
touch(100, 760, `UI-CHECKS @ 1 = ${pixel(100, 760, 0)} AND`);
touch(680, 760, `UI-CHECKS @ 3 =`);
touch(1120, 900, `UI-STEP @ 2 = UI-LAST-ROWS @ 35 < AND`);
touch(740, 900, `UI-STEP @ 1 =`);
touch(300, 1040, `UI-EDIT @ 1 =`);
touch(70, 1180, `UI-NAME C@ 113 = UI-LEN @ 1 = AND`);
touch(190, 1180, `UI-LEN @ 2 =`);
touch(700, 1560, `UI-LEN @ 1 =`);
touch(250, 1560, `UI-LEN @ 2 = UI-NAME 1+ C@ 32 = AND`);
touch(1000, 1560, `UI-EDIT @ 0=`);
touch(120, 90, `UI-PAGE @ 0=`);
touch(300, 330, `UI-PAGE @ 1 = UI-LEVEL @ 80 = AND UI-LEN @ 2 = AND`);
touch(120, 90, `UI-PAGE @ 0=`);
// Widgets: move progress, switch tabs, swipe the list, both dialog choices, toast.
touch(900, 330, `UI-PAGE @ 2 =`);
lines.push('TICKS 1001 - UI-UPDATE-AT ! UI-TICK UI-FLUSH UI-PROGRESS @ 5 = UI-TEST');
touch(1000, 300, `UI-PLAY @ 0=`);
touch(1000, 300, `UI-PLAY @ 0= 0=`);
touch(900, 460, `UI-TAB @ 1 =`);
touch(300, 460, `UI-TAB @ 0=`);
touch(300, 980, `UI-LIST @ 3 =`, [300, 560]);
touch(300, 1180, `UI-DIALOG @ 1 =`);
touch(900, 1440, `UI-DIALOG @ 0= UI-TOAST @ 2 = AND`);
touch(300, 1180, `UI-DIALOG @ 1 =`);
touch(300, 1440, `UI-DIALOG @ 0= UI-TOAST @ 3 = AND`);
touch(900, 1180, `UI-TOAST @ 1 = ${pixel(56, 1376, 0)} AND`);
lines.push('TICKS 1- UI-TOAST-AT ! TICKS 1001 - UI-UPDATE-AT ! UI-TICK UI-FLUSH UI-TOAST @ 0= UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
// Drawing: all three pens, interpolated stroke, clear.
touch(300, 620, `UI-PAGE @ 3 = ${pixel(300, 600, 255)} AND`);
touch(150, 250, `UI-PEN @ 1 =`);
touch(300, 600, `${pixel(303, 603, 0)}`);
touch(450, 250, `UI-PEN @ 2 =`);
touch(400, 600, `${pixel(414, 614, 0)}`);
touch(750, 250, `UI-PEN @ 3 =`);
touch(500, 600, `${pixel(620, 611, 0)}`, [700, 600]);
touch(500, 800, `${pixel(720, 811, 0)}`, [[600, 800], [700, 800], [800, 800]]);
touch(1040, 250, `${pixel(620, 611, 255)} ${pixel(720, 811, 255)} AND`);
touch(120, 90, `UI-PAGE @ 0=`);
// Counter and clock / about.
touch(900, 620, `UI-PAGE @ 4 =`);
touch(900, 840, `UI-COUNTER @ 1 =`);
touch(300, 840, `UI-COUNTER @ 0=`);
touch(900, 840, `UI-COUNTER @ 1 =`);
touch(300, 1100, `UI-COUNTER @ 0=`);
touch(120, 90, `UI-PAGE @ 0=`);
touch(300, 900, `UI-PAGE @ 5 = ${pixel(48, 300, 255)} AND`);
lines.push('TICKS 1001 - UI-UPDATE-AT ! UI-TICK UI-FLUSH UI-CLOCK@ 0 > UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
touch(900, 900, `UI-PAGE @ 6 = UI-COUNT @ 10 > AND`);
lines.push('TICKS 1001 - UI-UPDATE-AT ! UI-TICK UI-FLUSH UI-FPS @ 0 > UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
// Lab: every pattern and known refresh mode, then ten alternating updates and full.
touch(300, 1170, `UI-PAGE @ 7 = ${pixel(60, 520, 0)} AND ${pixel(1170, 520, 255)} AND`);
touch(900, 260, `UI-PATTERN @ 1 = ${pixel(60, 520, 0)} AND ${pixel(140, 520, 255)} AND`);
touch(300, 410, `UI-PATTERN @ 2 = ${pixel(56, 540, 0)} AND`);
touch(900, 410, `UI-PATTERN @ 3 = ${pixel(640, 1044, 0)} AND`);
touch(300, 1310, `UI-LAST-WAVE @ 1 =`);
lines.push('UI-TICK UI-FLUSH UI-LAB-PENDING @ 0= UI-TEST');
touch(600, 1310, `UI-LAST-WAVE @ 2 =`);
lines.push('UI-TICK UI-FLUSH UI-LAB-PENDING @ 0= UI-TEST');
touch(1000, 1310, `UI-GHOST @ 10 =`);
lines.push(': UI-GHOST-TEST 11 FOR UI-TICK UI-FLUSH NEXT ;');
lines.push('UI-GHOST-TEST UI-GHOST @ 0= UI-GHOST-START @ 0= AND UI-COUNT @ UI-TEST-COUNT @ - 12 = AND UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
// Speed and information.
touch(900, 1170, `UI-PAGE @ 8 =`);
touch(70, 1180, `UI-SPEED-LEN @ 1 = UI-KEY-PENDING @ 2 = AND`);
lines.push('UI-TICK UI-FLUSH UI-KEY-PENDING @ 0= UI-TEST');
touch(500, 900, `UI-SPEED-RUN @ 9 =`);
lines.push(': UI-SPEED-TEST 9 FOR UI-TICK UI-FLUSH NEXT ;');
lines.push('UI-SPEED-TEST UI-SPEED-RUN @ 0= UI-COUNT @ UI-TEST-COUNT @ - 11 = AND UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
touch(300, 1460, `UI-PAGE @ 9 = ${pixel(52, 1188, 204)} AND`);
touch(600, 1470, `UI-PAGE @ 9 =`);
lines.push('UI-MEMORY 0 > UI-UPTIME 0 > AND UI-TEST');
touch(600, 1240, `UI-PAGE @ 9 = UI-COUNT @ UI-TEST-COUNT @ = AND`, null, false);
touch(120, 90, `UI-PAGE @ 0=`);
touch(120, 90, `UI-EXIT @ 1 =`);
lines.push('UI-KEY-MS @ . UI-SPEED-MS @ . UI-LAB-PART @ . UI-LAB-FULL @ . UI-GHOST-MS @ . ." KUI timing ms" CR');
module.exports = {events: Buffer.concat(events), lines, count: lines.filter(l => l.endsWith(" UI-TEST")).length};
