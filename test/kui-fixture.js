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
function touch(x, y, check, move, refresh = true, downCheck = '', feedback = true) {
  event(3, 47, 0); event(3, 57, 1); point(x, y);
  const burst = move && Array.isArray(move[0]);
  if (burst) move.forEach(p => point(...p));
  else if (move) point(...move);
  event(3, 57, -1); event(0, 0, 0);
  lines.push('UI-BEFORE UI-ONCE');
  lines.push(feedback ? `${x} . ${y} . UI-DOWN-FEEDBACK UI-TEST` : 'UI-ARMED @ 0= UI-FEEDBACK-COUNT @ UI-TEST-FEEDBACK @ = AND UI-TEST');
  if (downCheck) lines.push(`${downCheck} UI-TEST`);
  lines.push(`${burst ? 'UI-BURST' : move ? 'UI-ONCE UI-ONCE' : 'UI-ONCE'} ${check}${!refresh || check === 'UI-EXIT @ 1 =' ? '' : ` ${move ? 2 : 1} UI-UPDATED AND`} UI-TEST`);
  lines.push(`UI-ARMED @ 0= UI-FEEDBACK-COUNT @ UI-TEST-FEEDBACK @ - ${feedback ? 2 : 0} = AND UI-TEST`);
}
const pixel = (x, y, grey) => `${x} ${y} UI-PAINTED ${grey} =`;
lines.push(`UI-START ${pixel(32, 220, 0)} UI-LAST-WAVE @ 2 = AND UI-REQ-WAVE 2 = AND UI-TEST`);
touch(300, 330, `UI-PAGE @ 1 = ${pixel(408, 196, 0)} AND UI-REQ-WAVE 2 = AND`, null, true,
  `UI-PAGE @ 0= ${pixel(32,220,255)} AND ${pixel(40,228,0)} AND 4 6 UI-PRESSED AND`);
touch(450, 250, `UI-CONTRAST @ 0= ${pixel(424, 220, 255)} AND ${pixel(408,196,0)} AND UI-REQ-WAVE 3 = AND`, null, true,
  `UI-CONTRAST @ 1 = ${pixel(408,196,255)} AND ${pixel(424,220,255)} AND 3 4 UI-PRESSED AND`);
touch(1050, 250, `UI-PLAY @ 0= ${pixel(1000, 220, 255)} AND`);
touch(1050, 250, `UI-PLAY @ 0= 0=`);
touch(300, 450, `UI-LEVEL @ 80 =`, [950, 450], true, '', false);
touch(900, 640, `UI-SIZE @ 1 = ${pixel(640, 590, 0)} AND`);
touch(100, 760, `UI-CHECKS @ 1 = ${pixel(100, 760, 0)} AND`);
touch(680, 760, `UI-CHECKS @ 3 =`);
touch(1120, 900, `UI-STEP @ 2 = UI-LAST-ROWS @ 35 < AND`);
touch(740, 900, `UI-STEP @ 1 =`);
touch(300, 1040, `UI-EDIT @ 1 =`);
touch(70, 1180, `UI-NAME C@ 113 = UI-LEN @ 1 = AND UI-REQ-WAVE 1 = AND`);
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
touch(300, 980, `UI-LIST @ 3 = ${pixel(48,928,0)} AND`, [300, 560], true,
  `UI-LIST @ 0= ${pixel(48,928,255)} AND ${pixel(300,980,0)} AND 19 4 UI-PRESSED AND`);
touch(300, 560, `UI-LIST @ 3 = ${pixel(48,544,0)} AND 11 4 UI-REGION AND`, null, false,
  `UI-LIST @ 3 = ${pixel(48,544,255)} AND 11 4 UI-PRESSED AND`);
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
touch(300, 600, `${pixel(303, 603, 0)}`, null, true, '', false);
touch(450, 250, `UI-PEN @ 2 =`);
touch(400, 600, `${pixel(414, 614, 0)}`, null, true, '', false);
touch(750, 250, `UI-PEN @ 3 =`);
touch(500, 600, `${pixel(620, 611, 0)}`, [700, 600], true, '', false);
touch(500, 800, `${pixel(720, 811, 0)}`, [[600, 800], [700, 800], [800, 800]], true, '', false);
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
touch(300, 1310, `UI-LAST-WAVE @ 1 = UI-REQ-WAVE 1 = AND`);
lines.push('UI-TICK UI-FLUSH UI-LAB-PENDING @ 0= UI-TEST');
touch(600, 1310, `UI-LAST-WAVE @ 2 = UI-REQ-WAVE 2 = AND`);
lines.push('UI-TICK UI-FLUSH UI-LAB-PENDING @ 0= UI-TEST');
touch(1000, 1310, `UI-GHOST @ 10 =`);
lines.push(': UI-GHOST-TEST 11 FOR UI-TICK UI-FLUSH NEXT ;');
lines.push('UI-GHOST-TEST UI-GHOST @ 0= UI-GHOST-START @ 0= AND UI-ACTIONS UI-TEST-COUNT @ - 12 = AND UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
// Speed and information. Exercise monochrome typing after the grey Settings keys.
lines.push("1 UI-CONTRAST !");
touch(900, 1170, `UI-PAGE @ 8 =`);
touch(70, 1180, `UI-SPEED-LEN @ 1 = UI-KEY-PENDING @ 2 = AND UI-REQ-WAVE 6 = AND ${pixel(16,1120,0)} AND`, null, true,
  `UI-SPEED-LEN @ 0= ${pixel(16,1120,255)} AND ${pixel(24,1128,0)} AND 24 3 UI-PRESSED AND`);
lines.push('UI-TICK UI-FLUSH UI-KEY-PENDING @ 0= UI-TEST');
touch(190, 1180, 'UI-SPEED-LEN @ 2 = UI-REQ-WAVE 6 = AND');
lines.push('UI-TICK UI-FLUSH');
touch(310, 1180, 'UI-SPEED-LEN @ 3 = UI-REQ-WAVE 6 = AND UI-SPEED-NAME C@ 113 = AND UI-SPEED-NAME 1+ C@ 119 = AND UI-SPEED-NAME 2 + C@ 101 = AND');
lines.push('UI-TICK UI-FLUSH');
touch(500, 900, `UI-SPEED-RUN @ 9 =`);
lines.push(': UI-SPEED-TEST 9 FOR UI-TICK UI-FLUSH NEXT ;');
lines.push('UI-SPEED-TEST UI-SPEED-RUN @ 0= UI-ACTIONS UI-TEST-COUNT @ - 11 = AND UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
touch(300, 1460, `UI-PAGE @ 9 = ${pixel(52, 1188, 204)} AND`);
touch(600, 1470, `UI-PAGE @ 9 =`);
lines.push('UI-MEMORY 0 > UI-UPTIME 0 > AND UI-TEST');
touch(600, 1240, `UI-PAGE @ 9 = UI-ACTIONS UI-TEST-COUNT @ = AND`, null, false, '', false);
touch(120, 90, `UI-PAGE @ 0=`);
// Paper lab, including real FBInk/eips execution in the Linux guest.
touch(900, 1460, `UI-PAGE @ 10 = PLAB-BACKEND @ 1 = AND PLAB-WAIT @ 1 = AND`);
touch(1000, 200, `PLAB-BACKEND @ 2 =`);
touch(910, 285, `PLAB-WAVE @ 4 =`);
touch(470, 370, `PLAB-FLASH @ 1 =`);
touch(770, 370, `PLAB-WAIT @ 0=`);
touch(470, 455, `PLAB-SIZE @ 1 =`);
touch(620, 550, `PLAB-ACTION @ 1 = PLAB-LEFT @ 1 = AND`);
lines.push('UI-TICK UI-FLUSH PLAB-LEFT @ 0= PLAB-COUNT @ 1 = AND 16 936 UI-PAINTED 0= AND 1215 936 UI-PAINTED 255 = AND UI-TEST');
touch(620, 200, `PLAB-BACKEND @ 1 =`);
touch(120, 285, `PLAB-WAVE @ 0=`);
touch(120, 370, `PLAB-FLASH @ 0=`);
touch(1060, 370, `PLAB-WAIT @ 1 =`);
touch(120, 455, `PLAB-SIZE @ 0=`);
touch(200, 550, `PLAB-ACTION @ 0= PLAB-LEFT @ 2 = AND`);
lines.push('UI-TICK UI-FLUSH PLAB-LEFT @ 1 = 586 880 UI-PAINTED 0= AND UI-TEST');
lines.push('UI-TICK UI-FLUSH PLAB-LEFT @ 0= PLAB-COUNT @ 3 = AND 586 880 UI-PAINTED 255 = AND UI-TEST');
touch(1060, 90, `PLAB-ACTION @ 9 = PLAB-LEFT @ 1 = AND`);
lines.push('UI-TICK UI-FLUSH PLAB-LEFT @ 0= PLAB-COUNT @ 4 = AND PLAB-GHOST @ 0= AND PLAB-BACKEND @ 1 = AND UI-TEST');
touch(120, 90, `UI-PAGE @ 0=`);
touch(120, 90, `UI-EXIT @ 1 =`);
lines.push('UI-KEY-MS @ . UI-SPEED-MS @ . UI-LAB-PART @ . UI-LAB-FULL @ . UI-GHOST-MS @ . ." KUI timing ms" CR');
const checks = `VARIABLE UI-TESTS VARIABLE UI-TEST-COUNT VARIABLE UI-TEST-FEEDBACK
: UI-ACTIONS UI-COUNT @ UI-FEEDBACK-COUNT @ - ;
: UI-BEFORE UI-ACTIONS UI-TEST-COUNT ! UI-FEEDBACK-COUNT @ UI-TEST-FEEDBACK ! ;
: UI-ONCE UI-FEEDBACK-COUNT @ >R UI-ACTIONS >R UI-POLL UI-FLUSH
  UI-ACTIONS R> - 1 > UI-FEEDBACK-COUNT @ R> - 1 > OR IF S" UI double refresh" ERROR THEN ;
: UI-BURST UI-FEEDBACK-COUNT @ >R UI-ACTIONS >R UI-PUMP
  UI-ACTIONS R> - 1 > UI-FEEDBACK-COUNT @ R> - 1 > OR IF S" UI double refresh" ERROR THEN ;
: UI-UPDATED UI-ACTIONS UI-TEST-COUNT @ - SWAP 1+ 1 SWAP WITHIN ;
: UI-REGION-WAVE ( row count wave -- f ) DUP UI-LAST-WAVE @ = SWAP UI-REQ-WAVE = AND >R
  UI-LAST-ROWS @ = SWAP UI-REQ-FIRST = AND R> AND ;
: UI-REGION ( row count -- f ) 1 UI-REGION-WAVE ;
: UI-PRESSED ( row count -- f ) UI-PAGE @ 8 = UI-ARM-Y @ 1120 < 0= AND UI-CONTRAST @ AND IF 6 ELSE 1 THEN UI-REGION-WAVE UI-FEEDBACK-COUNT @ UI-TEST-FEEDBACK @ - 1 = AND
  UI-ACTIONS UI-TEST-COUNT @ = AND UI-ARMED @ AND ;
: UI-DOWN-FEEDBACK UI-ARM-Y @ 16 - 46 / UI-ARM-Y @ UI-ARM-H @ + 16 - 45 + 46 / OVER - UI-PRESSED
  UI-LAST-ROWS @ 46 * DUP . 1248 * . ." KUI press x, y, rows, bytes" CR ;`;
module.exports = {events: Buffer.concat(events), lines, checks, count: lines.filter(l => l.endsWith(" UI-TEST")).length};
