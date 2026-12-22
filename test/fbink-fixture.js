// Exercise the same sender and refresh policy in the JS VM and Linux guest.
const lines = `DECIMAL
: FBINK-LOG FOR COUNT SERIAL NEXT DROP 13 SERIAL 10 SERIAL ;
: FBINK-TEST-RUN
  PAPER-SENDER SEND @ ['] FBINK = KKEY-TEST
  S" FBINK CASE page" FBINK-LOG 7 ATTR ! PAGE INVALIDATE FRAME
  S" FBINK CASE key" FBINK-LOG 110 1370 KKEY-DOWN 30 = KKEY-TEST KKEY-UP 3100 PAPER-IDLE
  S" FBINK CASE typing" FBINK-LOG 65 PUT FRAME 3100 PAPER-IDLE
  S" FBINK CASE newpage" FBINK-LOG PAGE FRAME
  S" FBINK CASE ghost" FBINK-LOG PAPER-TYPE20 1001 PAPER-IDLE
  S" FBINK CASE merge" FBINK-LOG 0 0 AT 65 PUT 0 2 AT 66 PUT FRAME 3100 PAPER-IDLE
  S" FBINK CASE picture" FBINK-LOG 1 PAPER-RAW-GREYS ! 0 4 AT 65 PUT FRAME 3100 PAPER-IDLE 3100 PAPER-IDLE 0 PAPER-RAW-GREYS !
  S" FBINK CASE end" FBINK-LOG ;
FBINK-TEST-RUN
`;
const args = (top, height, wave, left=16, width=1200) => `fbink <-q> <-s> <top=${top},left=${left},width=${width},height=${height}> <-W> <${wave}>${wave === "GC16" ? " <-f> <-w>" : ""}`;
const expected = {
  fallback: ['eips 1 <> <>', 'eips 1 <> <>', 'eips 2 <-f> <>'],
  page: [args(16, 1610, 'GC16')],
  key: [args(1350, 92, 'DU', 104, 80), args(1350, 92, 'DU', 104, 80)],
  typing: [args(16, 46, 'DU', 16, 32)],
  newpage: [args(16, 46, 'DU', 16, 32)],  // a PAGE that redraws one row is typing, not a new page
  ghost: [args(16, 46, 'DU', 16, 32), ...Array(19).fill(args(16, 46, 'DU', 16, 16)), args(16, 46, 'GC16')],
  merge: [args(16, 138, 'DU', 16, 32)],
  picture: [args(108, 138, 'DU'), args(108, 138, 'GL16')],
};
function check(log) {
  let active = '', observed = {};
  for (const line of log.split(/\r?\n/).map(s => s.trim())) {
    const match = /^FBINK CASE (\w+)$/.exec(line);
    if (match) {
      active = match[1];
      if (active !== 'end') observed[active] = [];
    } else if (active && active !== 'end' && /^(fbink |eips )/.test(line)) observed[active].push(line);
  }
  for (const [name, want] of Object.entries(expected)) {
    if (JSON.stringify(observed[name]) !== JSON.stringify(want)) throw Error(`FBInk ${name}: expected ${JSON.stringify(want)}, got ${JSON.stringify(observed[name])}`);
  }
  return Object.values(expected).reduce((n, calls) => n + calls.length, 0);
}
module.exports = {lines, check};
