#!/usr/bin/env node
// Alpine armv7 netboot kernel and initramfs in build/. No disks or network.
const fs = require('fs'), run = require('child_process').execFileSync;
run('node', ['tools/elf32.js']);
fs.mkdirSync('build/overlay', {recursive:true});
fs.mkdirSync('build/overlay/watch', {recursive:true});
fs.writeFileSync('build/overlay/watch/kindle.sh', fs.readFileSync('tools/kindle.sh','utf8')
  .replace('/dev/fb0','/fb').replace('-c "$fb"', '-f "$fb"')
  .replace('/usr/sbin/eips','/bin/true').replace('seconds=120','seconds=2'));
// Linux input_event, type B multitouch. Tap the selected sys folder once (it must
// not open), select hello.fth, F4, a, Ctrl-S, F10.
const events = [];
function event(type, code, value) {
  const b = Buffer.alloc(16);
  b.writeUInt16LE(type,8); b.writeUInt16LE(code,10); b.writeInt32LE(value,12);
  events.push(b);
}
for (const [x,y] of [[3,2],[3,4],[26,24],[8,29],[2,29],[14,29],[77,24]]) {
  event(3,47,0); event(3,57,1);
  event(3,53,16+x*15); event(3,54,16+y*46); event(0,0,0);
  event(3,57,-1); event(0,0,0);
}
fs.writeFileSync('build/overlay/events', Buffer.concat(events));
const kui = require('./kui-fixture');
const kkey = require('./kkey-fixture');
const paper = require('./paper-fixture');
const fbink = require('./fbink-fixture');
const mouse = require('./kmouse-fixture');
fs.writeFileSync('build/overlay/mouse-events', mouse.events);
fs.writeFileSync('build/overlay/ui-events', kui.events);
fs.copyFileSync('build/linux32', 'build/overlay/forth');
fs.writeFileSync('build/overlay/init', `#!/bin/sh
export PATH=/bin:/sbin:/usr/bin:/usr/sbin
/bin/busybox --install -s
mount -t proc proc /proc
mount -t devtmpfs dev /dev
echo START
mkdir -p /usr/sbin
cat > /usr/sbin/eips <<'END'
#!/bin/sh
echo "eips $# <$1> <$2>"
END
chmod +x /usr/sbin/eips
echo 'FBINK CASE fallback'
/forth <<'END'
PAPER-SENDER 0 1 1 REQUEST 0 1 3 REQUEST 0 1 2 REQUEST
BYE
END
echo 'FBINK CASE end'
# This path exists only in the disposable guest, where it is an argv recorder.
mkdir -p /mnt/us/libkh/bin
cat > /mnt/us/libkh/bin/fbink <<'END'
#!/bin/sh
printf 'fbink'
for arg do printf ' <%s>' "$arg"; done
echo
END
chmod +x /mnt/us/libkh/bin/fbink
mkdir -p /usr/bin
printf '#!/bin/sh\ncase "$2" in activeContext) echo :0:app://test.App;; *) echo 0;; esac\n' >/usr/bin/lipc-get-prop
printf '#!/bin/sh\necho "lipc $*"\n' >/usr/bin/lipc-set-prop
chmod +x /usr/bin/lipc-get-prop /usr/bin/lipc-set-prop
echo abcdef >/sample
dd if=/dev/zero of=/fb bs=1248 count=1648 2>/dev/null
: >/updates
/forth <<'END'
ARCH @ . 6 7 * .
HZ . TICKS 20 MS TICKS SWAP - 19 < .
CREATE PATH S" /sample" S, 0 C,
128 BUFFER DATA
PATH 0 OPEN DUP DATA 6 READ DATA SWAP TYPE CLOSE
1 DATA 6 WRITE .
CREATE ROOT S" /" S, 0 C,
ROOT 0 OPEN DUP DATA 128 GETDENTS 0 > . CLOSE
0 0 0 20 SYS3 2 0 37 SYS3
0 ORIGIN - @ .
77 .
DESK
N @ . INCLUDE hello.fth
1 UPDATE 16 + ! EIPS 2 UPDATE 16 + ! EIPS
CREATE EVFILE S" /events" S, 0 C,
EVFILE 0 LOPEN TOUCH-FD !
: REPLAY KEYBOARD 1 TOUCH-ONLY ! ['] TOUCH IDLE ! NC 0 IDLE ! 0 TOUCH-ONLY ! ;
REPLAY
KEYTEXT 4000 ERASE 7 ATTR !
S" hello.fth" RESOLVE FETCH DROP C@ .
CP hello.fth copy.fth
S" copy.fth" RESOLVE FETCH DROP C@ .
CREATE FAKE S" /fb" S, 0 C,
CREATE LOGFILE S" /updates" S, 0 C,
LOGFILE 1 LOPEN RECORD-FD ! ' RECORD SEND !
FAKE 2 LOPEN 1248 FB-MAP
: PIC PAGE 65 PUT FRAME FRAME ;
PIC BYE
END
md5sum /fb
od -An -tu4 -N24 /updates
wc -c </updates
/forth <<'END'
CREATE FAKE S" /fb" S, 0 C,
CREATE LOGFILE S" /updates" S, 0 C,
LOGFILE 1 LOPEN RECORD-FD ! ' RECORD SEND !
FAKE 2 LOPEN 1248 FB-MAP
: PIC PAGE 65 PUT FRAME 66 PUT FRAME 650 MS FRAME FRAME ;
PIC BYE
END
md5sum /fb
od -An -tu4 -j96 -N24 /updates
od -An -tu4 -j192 -N24 /updates
wc -c </updates
/forth <<'END'
CREATE FAKE S" /fb" S, 0 C,
FAKE 2 LOPEN 1248 FB-MAP
: PIC PAGE 65 PUT FRAME ;
PIC 4321 . BYE
END
dd if=/dev/zero of=/keyfb bs=1248 count=1648 2>/dev/null
: >/keyupdates
/forth <<'END'
DESK
CREATE KEYFB S" /keyfb" S, 0 C,
CREATE KEYLOG S" /keyupdates" S, 0 C,
KEYFB 2 LOPEN 1248 FB-MAP KEYLOG 1 LOPEN RECORD-FD ! ' RECORD SEND !
: KKEY-RECORD-SEND RECORD ;
: KKEY-PIXEL 1248 * + >R FB-FD @ EV PTR 1 0 R> 0 180 SYSCALL 1 = 0= IF S" KKEY fb read" ERROR THEN EV C@ ;
${kkey}
${paper}
${fbink.lines}
CREATE MOUSEFILE S" /mouse-events" S, 0 C,
MOUSEFILE 0 LOPEN PAPER-MOUSE-FD !
' RECORD SEND !
${mouse.lines}
BYE
END
/forth <<'END'
DESK INCLUDE /sys/kui.fth
CREATE UIFB S" /fb" S, 0 C,
CREATE UIEV S" /ui-events" S, 0 C,
UIFB 2 LOPEN 1248 FB-MAP UIEV 0 LOPEN TOUCH-FD !
CREATE UILOG S" /updates" S, 0 C,
UILOG 1 LOPEN RECORD-FD ! ' RECORD SEND !
: UI-PAINTED UI-PIX FB @ - >R FB-FD @ EV PTR 1 0 R> 0 180 SYSCALL 1 = 0= IF S" UI fb read" ERROR THEN EV C@ ;
: UI-REQ-FIRST UPDATE @ 16 - 46 / ;
: UI-REQ-WAVE REQUEST-WAVE @ ;
${kui.checks}
: UI-TEST 1 UI-TESTS +! 0= IF UI-TESTS @ . S" UI test" ERROR THEN SP@ S0 = 0= IF UI-TESTS @ . S" UI stack" ERROR THEN ;
${kui.lines.join('\n')}
UI-TESTS @ . ." KUI tests passed" CR
UI-COUNT @ . UI-MS @ . UI-TOTAL @ . ." updates, last ms, total ms" CR
0 UI-EXIT ! 10 UI-GO UI-FLUSH
0 PLAB-BACKEND ! 0 PLAB-WAVE ! 0 PLAB-FLASH ! 0 PLAB-SIZE ! 0 PLAB-START UI-FLUSH
UI-TICK UI-FLUSH
: PLAB-LINUX-CHECK
  PLAB-FAIL @ 1 = PLAB-BACKEND @ 1 = AND PLAB-LEFT @ 0= AND KDRV-LAB-LOCK @ 1 = AND
  KDRV-LAB-SEND-RC @ -25 = AND KDRV-LAB-SUB-RC @ -2147483648 = AND
  KDRV-LAB-DONE-RC @ -2147483648 = AND
  0= IF S" Paper lab Linux fallback" ERROR THEN
  SP@ S0 = 0= IF S" Paper lab Linux stack" ERROR THEN ." Paper lab ENOTTY fallback passed" CR ;
PLAB-LINUX-CHECK
BYE
END
/forth </dev/null
before=$(stty -g)
/forth </dev/console &
pid=$!
for i in 1 2 3 4 5 6 7 8; do [ "$before" != "$(stty -g)" ] && break; sleep 1; done
[ "$before" != "$(stty -g)" ] && echo RAW
kill -INT $pid
sleep 1
kill -TERM $pid
wait $pid
[ "$before" = "$(stty -g)" ] && echo RESTORED
# Watch a crashed child and a stuck child. Only a RAM file stands in for fb0.
mkdir -p /dev/shm
mount -t tmpfs tmpfs /dev/shm
cd /watch
printf '#!/bin/sh\nwhile :; do sleep 1; done\n' >/usr/bin/Xorg
chmod +x /usr/bin/Xorg
/usr/bin/Xorg &
xorg=$!
for mode in crash stall; do
  printf '#!/bin/sh\necho damaged >/fb\necho "xstate $(cut -d" " -f3 /proc/%s/stat)"\n' $xorg >linux32
  if [ "$mode" = crash ]; then echo 'kill -KILL $$' >>linux32
  else echo 'exec sleep 10' >>linux32; fi
  chmod +x linux32
  before=$(md5sum /fb)
  sh ./kindle.sh
  [ $? -eq 137 ] && [ "$before" = "$(md5sum /fb)" ] && echo "$mode restored"
done
echo "xafter $(cut -d' ' -f3 /proc/$xorg/stat)"
echo DONE
poweroff -f
`, {mode:0o755});
run('sh', ['-ec', `cd build
(cd overlay && find . | cpio -o -H newc 2>/dev/null | gzip -1) > extra.gz
cat initramfs-lts extra.gz > linux.gz`]);
const log = 'build/linux32.log', fd = fs.openSync(log,'w');
// TCG shares the build host with other emulators. Allow the widget and
// refresh-policy tests to finish as well as both launcher recovery cases.
run(process.env.TURN_SH || (process.env.TURN ? 'env' : '../forth-os-arm/build/live/small.sh'),
  'timeout 180 qemu-system-arm -M virt -cpu max -m 256 -nographic -nic none -no-reboot -kernel build/vmlinuz-lts -initrd build/linux.gz -append'.split(' ')
  .concat('console=ttyAMA0 rdinit=/init quiet'), {stdio:['ignore',fd,fd]});
const s = fs.readFileSync(log,'latin1');
for (const ok of ['4 42 ', 'Hello from a file!', 'eips 1 <> <>', 'eips 2 <-f> <>', '1000 0 ', 'abcdef6  ok', '-1 ', 'CPU fault', '77 ', '^C', 'RAW','RESTORED', 'crash restored', 'stall restored', 'DONE', '4321 ', 'lipc com.lab126.appmgrd start app://test.App', 'lipc com.lab126.powerd preventScreenSaver 0', 'xstate T', 'xafter S', kui.count + ' KUI tests passed'])
  if (!s.includes(ok)) throw Error('missing ' + ok + ' in ' + log);
if (s.includes('fb write')) throw Error('fb write in ' + log);
if (!s.includes('46 92 114816 KKEY tests, rows, bytes per press') ||
    !s.includes('8 46 57408 KKEY bar tests, rows, bytes per press') || /KKEY .* \?/.test(s)) throw Error('KKEY assertion in ' + log);
if (!s.includes('11 KMOUSE tests passed')) throw Error('KMOUSE assertion in ' + log);
if (!s.includes('18 PAPER policy tests passed') || /PAPER (test|stack) \?/.test(s)) throw Error('PAPER assertion in ' + log);
console.log(fbink.check(s), 'FBInk/eips argv checks passed');
if (/UI (test|stack|double refresh|fb read) \?/.test(s)) throw Error('KUI assertion in ' + log);
for (const ok of [
  'Grey ramp EIPS GC16 1200x46 full',
  'fbink <-q> <-s> <top=880,left=586,width=64,height=64> <-W> <DU> <-w>',
  'fbink <-q> <-s> <top=0,left=0,width=1236,height=1648> <-W> <GC16> <-f> <-w>',
  'rc FFFFFFE7/--/--'
]) if (!s.includes(ok)) throw Error('Paper lab guest missing '+ok);
if (!s.split(/\r?\n/).some(line => line.trim()==='Paper lab ENOTTY fallback passed') ||
    /Paper lab Linux (fallback|stack) \?/.test(s)) throw Error('Paper lab Linux fallback assertion');
console.log('Paper lab guest argv and ENOTTY fallback passed');

// Independently stretch the public-domain glyphs and compare all bytes,
// including margins, row padding, the inverted cursor and blank keyboard.
const font = fs.readFileSync('forth/font.fth','utf8').match(/^[0-9A-F]{32}$/gm);
for (const [letters, ink] of [['A',255], ['AB',255]]) {
  const frame = Buffer.alloc(1248*1648);
  for (let i = 0; i <= letters.length; i++) {
    const glyph = Buffer.from(font[letters.charCodeAt(i) || 32], 'hex');
    for (let y = 0; y < 46; y++) for (let x = 0; x < 15; x++)
      if (i === letters.length || glyph[Math.floor(y/3)] & (128 >> (x >> 1)))
        frame[(16+y)*1248+16+i*15+x] = ink;
  }
  const hash = require('crypto').createHash('md5').update(frame).digest('hex');
  if (!s.includes(hash)) throw Error('picture ' + letters + ' expected ' + hash);
}
if (!/16\s+24\s+40\s+46\s+6\s+0\s/.test(s)) throw Error("A2");
if (!/16\s+16\s+1200\s+1610\s+2\s+1\s+96\s/.test(s) ||
    !/16\s+24\s+40\s+46\s+6\s+0\s+192\s/.test(s)) throw Error('dirty rows');
if ((s.match(/\n97  ok/g) || []).length !== 2 || s.includes(' ?\r'))
  throw Error('touch, editor or copy');
