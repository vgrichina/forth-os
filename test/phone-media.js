#!/usr/bin/env node
// Phone WAV decoder and PCM queue, with a deterministic mock ADSP.
const fs = require('fs');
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
  'ID @ 7 0 MEDIA-OPERATE MEDIA-ID @ 0= SOUND-LIVE @ 0= AND S" release and PCM close" ASSERT'
];
const code = `2000000 MEDIA-BUFFER ! VARIABLE ID VARIABLE FAILS
: ASSERT ( f a u -- ) ROT IF ." ok " ELSE 1 FAILS +! ." FAIL " THEN TYPE CR ;
${needs.join('\n')}
." failures " FAILS @ . CR .S BYE`;
run('arm', 'pcm-media', ['test/pcmmock.fth', 'build/pcmcore.fth'], code).then(result => {
  console.log(result); if (!/failures 0/.test(result) || /FAIL/.test(result)) process.exitCode = 1;
});
