#!/usr/bin/env node
// Phone WAV and MP3 validation and queue, with a deterministic mock ADSP.
const fs = require('fs'), os = require('os'), path = require('path');
const { execFileSync } = require('child_process');
const { run } = require('./paint.js');
const def = fs.readFileSync('phone/web/media.fth', 'latin1').split(/^\\ --- DOM bridge/m)[0];
fs.writeFileSync('build/pcmcore.fth', def);
function wave(n, channels = 2, rate = 16000) {
  const b = Buffer.alloc(56 + n);
  b.write('RIFF'); b.writeUInt32LE(b.length - 8, 4); b.write('WAVEJUNK', 8);
  b.writeUInt32LE(3, 16); b.write('fmt ', 24); b.writeUInt32LE(16, 28);
  b.writeUInt16LE(1, 32); b.writeUInt16LE(channels, 34); b.writeUInt32LE(rate, 36);
  b.writeUInt32LE(rate * channels * 2, 40); b.writeUInt16LE(channels * 2, 44); b.writeUInt16LE(16, 46);
  b.write('data', 48); b.writeUInt32LE(n, 52);
  for (let i = 0; i < n; i += 2) b.writeInt16LE(-1000, 56 + i);
  return b;
}
const uri = b => 'data:audio/wav;base64,' + b.toString('base64');
const good = wave(6000), bad = Buffer.from(good);
bad.writeUInt32LE(0x7fffffff, 52);
const badfmt = Buffer.from(good); badfmt.writeUInt16LE(32, 46);
const short = 'data:audio/wav;base64,AB==';
// Header-only synthetic MP3 frames verify byte delivery to a mock, not decoding.
const frame = Buffer.alloc(417);
frame.set([0xff, 0xfb, 0x90, 0x64]);
const id3 = Buffer.from([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 1, 0]);
const mp3 = Buffer.concat([id3, frame, frame, frame]);
const mixedRate = Buffer.from(mp3); mixedRate[id3.length + frame.length + 2] = 0x94;
const bigger = Buffer.alloc(522); bigger.set([0xff, 0xfb, 0xa0, 0x64]);
const variableMP3 = Buffer.concat([frame, bigger, frame, bigger, frame, bigger, frame, bigger, frame]);
const mp3URL = b => 'data:audio/mpeg;base64,' + b.toString('base64');
const needs = [
  'S" audio/wav" MEDIA-CAN? S" wav capability" ASSERT',
  'S" video/webm" MEDIA-CAN? 0= S" video unsupported" ASSERT',
  `S" ${uri(bad)}" 0 MEDIA-OPEN 0= S" oversized data chunk rejected" ASSERT`,
  `S" ${uri(badfmt)}" 0 MEDIA-OPEN 0= S" unsupported sample format rejected" ASSERT`,
  `S" ${short}" 0 MEDIA-OPEN 0= S" truncated WAV rejected" ASSERT`,
  `S" ${uri(good)}" 1 MEDIA-OPEN 0= S" video source rejected" ASSERT`,
  `S" ${uri(good)}" 0 MEDIA-OPEN DUP ID ! 0= 0= S" RIFF with odd metadata chunk parsed" ASSERT`,
  'MEDIA-RATE @ 3E80 = MEDIA-CHANNELS @ 2 = AND MEDIA-LENGTH @ 1770 = AND S" PCM format" ASSERT',
  'ID @ 4 1F4 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE',
  'MOCK-RATE @ 3E80 = MOCK-CH @ 2 = AND MOCK-LEFT @ 2 = AND MOCK-FIRST @ FE0C = AND S" volume and two-piece queue" ASSERT',
  '1 MOCK-LEFT ! MEDIA-PUMP MOCK-COUNT @ 3 = 4 MEDIA@ 20 = AND S" consume first piece and queue final short piece" ASSERT',
  '0 MOCK-LEFT ! MEDIA-PUMP 0 MEDIA@ 3 = 4 MEDIA@ 5D = AND PCM-LIVE @ 0= AND S" exact end and final duration" ASSERT',
  'ID @ 2 A MEDIA-OPERATE 4 MEDIA@ A = S" seek" ASSERT',
  'ID @ 3 1 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE MOCK-FIRST @ 0= S" mute PCM samples" ASSERT',
  'ID @ 1 0 MEDIA-OPERATE PCM-LIVE @ 0= 0 MEDIA@ 1 = AND S" pause drains current queue" ASSERT',
  'ID @ 2 0 MEDIA-OPERATE ID @ 5 7D0 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE MOCK-RATE @ 7D00 = S" playback rate" ASSERT',
  'ID @ 6 1 MEDIA-OPERATE 0 MOCK-LEFT ! MEDIA-PUMP 0 MOCK-LEFT ! MEDIA-PUMP MEDIA-PLAYING @ 0= 0= 0 MEDIA@ 0= AND S" loop" ASSERT',
  'ID @ 7 0 MEDIA-OPERATE MEDIA-ID @ 0= SOUND-LIVE @ 0= AND S" release and PCM close" ASSERT',
  'S" audio/mpeg" MEDIA-CAN? S" MP3 capability" ASSERT',
  `S" ${mp3URL(mp3.subarray(0, -1))}" 0 MEDIA-OPEN 0= S" truncated MP3 frame rejected" ASSERT`,
  `S" ${mp3URL(mixedRate)}" 0 MEDIA-OPEN 0= S" sample-rate changes rejected" ASSERT`,
  `S" ${mp3URL(variableMP3)}" 0 MEDIA-OPEN DUP ID ! 0= 0= M-MP3-FRAMES @ 9 = AND S" variable-bitrate MP3 indexed" ASSERT`,
  'ID @ 2 36 MEDIA-OPERATE MEDIA-POS @ 3AB = 4 MEDIA@ 34 = AND S" seek to frame after bitrate change" ASSERT',
  'ID @ 0 0 MEDIA-OPERATE 1 MOCK-LEFT ! MEDIA-PUMP ID @ 1 0 MEDIA-OPERATE MEDIA-POS @ 6 M-FRAME-AT @ = S" pause on consumed MP3 frame" ASSERT',
  'ID @ 0 0 MEDIA-OPERATE ID @ 2 1F MEDIA-OPERATE MEDIA-PLAYING @ MEDIA-POS @ 1A1 = AND S" seek during playback" ASSERT',
  'ID @ 2 3E8 MEDIA-OPERATE 0 MEDIA@ 3 = 4 MEDIA@ 3 MEDIA@ = AND S" seek beyond end does not restart" ASSERT',
  'ID @ 7 0 MEDIA-OPERATE 0 MOCK-MP3 !',
  `S" ${mp3URL(mp3)}" 0 MEDIA-OPEN DUP ID ! 0= 0= MEDIA-MP3 @ AND S" MP3 with ID3 accepted" ASSERT`,
  'MEDIA-LENGTH @ 4E3 = 3 MEDIA@ 4E = AND S" tag excluded and duration from frames" ASSERT',
  '1 MOCK-LIMIT-FAIL ! ID @ 0 0 MEDIA-OPERATE 8 MEDIA@ -2 = PCM-LIVE @ 0= AND S" limiter failure prevents playback" ASSERT',
  '0 MOCK-LIMIT-FAIL ! ID @ 3 1 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE MOCK-MP3 @ 0= S" muted MP3 cannot start audible playback" ASSERT',
  'ID @ 3 0 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE MOCK-MP3 @ 1 = MOCK-FIRST @ FBFF = AND 8 MEDIA@ 2 = AND S" compressed bytes reach limited decoder" ASSERT',
  '0 MOCK-LEFT ! MEDIA-PUMP 0 MEDIA@ 3 = 4 MEDIA@ 4E = AND PCM-LIVE @ 0= AND S" MP3 reaches end and closes" ASSERT',
  'ID @ 6 1 MEDIA-OPERATE ID @ 0 0 MEDIA-OPERATE 0 MOCK-LEFT ! MEDIA-PUMP MOCK-MP3 @ 3 = 0 MEDIA@ 0= AND S" MP3 loop reopens limited decoder" ASSERT',
  'ID @ 1 0 MEDIA-OPERATE 4 MEDIA@ 0= PCM-LIVE @ 0= AND S" pause before consumption stays at start" ASSERT',
  'ID @ 0 0 MEDIA-OPERATE 1 BAD-PIECES ! MEDIA-PUMP 7 MEDIA@ 3 = PCM-LIVE @ 0= AND S" decoder errors stop playback" ASSERT',
  'ID @ 7 0 MEDIA-OPERATE MEDIA-ID @ 0= SOUND-LIVE @ 0= AND S" release MP3" ASSERT'
];
const code = `2000000 MEDIA-BUFFER ! VARIABLE ID VARIABLE FAILS
: ASSERT ( f a u -- ) ROT IF ." ok " ELSE 1 FAILS +! ." FAIL " THEN TYPE CR ;
${needs.join('\n')}
." failures " FAILS @ . CR .S BYE`;
function browser() {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-phone-media-'));
  const fixture = path.join(temp, 'pages.json');
  const html = `<!doctype html><audio id="track" preload="none">
<source src="no.ogg" type="audio/ogg">
<source src="wide.mp3" type="audio/mpeg" media="(min-width:1000px)">
<source src="${mp3URL(mp3)}" type="audio/mpeg">
</audio><script>
const track = document.getElementById("track");
const report = (ok, name) => console.log((ok ? "ok " : "FAIL ") + name);
report(track.canPlayType("audio/mpeg") === "maybe" && track.canPlayType("video/webm") === "", "MP3 capability");
track.src = "${mp3URL(mp3.subarray(0, -1))}";
track.play().then(() => report(false, "malformed MP3"), error => {
  report(error.name === "NotSupportedError", "malformed MP3");
  track.removeAttribute("src");
  let ended = false;
  track.addEventListener("ended", () => { ended = true; });
  return track.play().then(() => {
    report(track.currentSrc.startsWith("data:audio/mpeg"), "source selection");
    report(track.duration === .078, "MP3 play promise and metadata");
    setTimeout(() => report(ended && track.ended && track.currentTime === track.duration, "MP3 ended"), 200);
  });
}).catch(error => console.log("FAIL " + error));
</script>`;
  const want = ['ok MP3 capability', 'ok malformed MP3', 'ok source selection', 'ok MP3 play promise and metadata', 'ok MP3 ended'];
  try {
    fs.writeFileSync(fixture, JSON.stringify([{ name: 'phone-mp3', html, want, ms: 1500 }]));
    const mock = fs.readFileSync('test/pcmmock.fth', 'latin1');
    const media = fs.readFileSync('phone/web/media.fth', 'latin1');
    const before = `${mock}
: PCM-LEFT MOCK-LEFT @ IF -1 MOCK-LEFT +! THEN MOCK-LEFT @ ;
${media}
HEX`;
    execFileSync(process.execPath, ['test/dom.js', 'arm', 'phone-mp3'], {
      env: { ...process.env, PAGES: fixture, BEFORE: before }, stdio: 'inherit'
    });
  } finally { fs.rmSync(temp, { recursive: true, force: true }); }
}

run('arm', 'pcm-media', ['test/pcmmock.fth', 'build/pcmcore.fth'], code).then(result => {
  console.log(result);
  if (!/failures 0/.test(result) || /FAIL/.test(result)) process.exitCode = 1;
  else if (process.argv.includes('--browser')) browser();
});
