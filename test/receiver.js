// sh phone/build.sh fake && node test/receiver.js
// Exercise the same Forth drawing and touch path on the emulated phone.
const fs = require('fs');
const { phone, computer, sleep, until, FB, STRIDE } = require('./phone.js');
const stations = require('../phone/stations.json');
const count = stations.length, middle = Math.floor(count/2)+1;
const angle = Math.floor((middle-1)*26214/(count-1))-13107;
const notch = Math.round((middle-1)*20/(count-1))+2;
const image = process.argv[2] || 'build/nc-fake';
(async () => {
  const p = phone('receiver', image+'.bin', image+'.rd', [], 120000), c = computer(p);
  const say = async (line, want) => {
    await c.type(line+'\r');
    await until(() => / ok\r?\n|\? line /.test(c.heard()), 30000);
    const reply=c.heard();
    if (!/ ok\r?\n/.test(reply) || want && !(typeof want === 'string' ? reply.includes(want) : want.test(reply))) throw Error(reply);
    console.log('ok',line);
  };
  function shot(name){
    const pixels=p.read(FB,STRIDE*1920);
    for(let i=0;i<pixels.length;i+=3){const t=pixels[i];pixels[i]=pixels[i+2];pixels[i+2]=t;}
    fs.writeFileSync('build/receiver-'+name+'.ppm',Buffer.concat([Buffer.from('P6\n1080 1920\n255\n'),pixels]));
  }
  try {
    await c.running(); await sleep(1500); await c.event(0x101); await c.event(0x201);
    await c.control(0,5,7,0,0); await c.control(0,9,1,0,0); await c.control(0x21,0x22,3,0,0);
    await say('INCLUDE /web.fth INCLUDE /sys/radio.fth INCLUDE /sys/receiver.fth');
    await say('DECIMAL LOAD-RECEIVER 1 BUSY ! 1 TUNED ! VOL-INIT VOL-NOTCH @ . -13107 DIAL-ANGLE ! 0 PRESET ! 0 RECEIVER', /21  ok/);
    shot('idle');
    await say('1 PIANO-KEY . 2 PIANO-KEY . 3 PIANO-KEY .', `${count} 1 2 `);
    await say(count+' TUNED ! 1 PIANO-KEY . 2 PIANO-KEY . 3 PIANO-KEY . 1 TUNED !', `${count-1} ${count} 1 `);
    await say('540 661 RECEIVER-HIT .', /-1 /);
    await say(': CHECK-TUNER STATION-COUNT FOR R@ STATION-NOTCH NOTCH-STATION R@ = 0= IF R@ . THEN NEXT ; 777 CHECK-TUNER .', /777  ok/);
    for(const [i,[,url]] of stations.entries()) {
      const a = (i/(count-1)-.5)*Math.PI*.8;
      const x = Math.round(540+276*Math.sin(a)), y = Math.round(661-276*Math.cos(a));
      await say(`${x} ${y} RECEIVER-HIT . ${i+1} STATION-URL TYPE`, `${i+1} ${url}`);
    }
    await say('120 1720 KNOB-TOUCH DROP 380 1720 KNOB-TOUCH DROP LOUD @ . KNOB-RELEASE .',/-68 -1 /);
    await say('380 1720 KNOB-TOUCH DROP LOUD @ . VOL-DB . KNOB-RELEASE .',/-16 -10 -1 /);
    await say('1 PRESET ! SOUND-ON DROP 0 RADIO-BYTES ! 0 RECEIVER-SWITCH DROP LOUD @ . FAKE-AMP @ .',/-10 28  ok/);
    await say('739 CDC@ . 740 CDC@ . 21 SET-VOL 739 CDC@ . 740 CDC@ .', /10 121 11 125 /);
    await say('777 21 SET-VOL LOUD @ . FAKE-AMP @ . 22 SET-VOL LOUD @ . FAKE-AMP @ . 23 SET-VOL LOUD @ . FAKE-AMP @ . 24 SET-VOL LOUD @ . FAKE-AMP @ . .',/-16 60 -14 52 -12 36 -10 28 777 /);
    await say('VOL-SYSTEM LOUD @ . FAKE-AMP @ . 739 CDC@ . 740 CDC@ . SOUND-OFF 0 PRESET !',/-16 60 11 125  ok/);
    await say('250 1500 KNOB-TOUCH . KNOB-RELEASE . LOUD @ .',/-1 -1 -38 /);
    await say('830 1500 KNOB-TOUCH . KNOB-RELEASE .',`-1 ${middle} `);
    await say(middle+' PRESET ! 1 RECEIVER 76 PANEL-TIME');
    shot('live');
    await say('DIAL-ANGLE @ . PRESET @ . TUNE-NOTCH @ .', `${angle} ${middle} ${notch} `);
    await say('695 1660 KNOB-TOUCH DROP 830 1500 KNOB-TOUCH DROP 985 1650 KNOB-TOUCH DROP KNOB-RELEASE .',`${count===middle?-1:count}  ok`);
    await say('540 1695 RECEIVER-HIT . 200 1260 RECEIVER-HIT . 855 1300 RECEIVER-HIT .',`0 ${middle-1} ${middle%count+1} `);
    await say('0 BUSY ! ALL-CHANGED');
  } finally { c.stop(); await sleep(50); p.stop(); }
})().catch(e=>{console.error(e);process.exitCode=1;});
