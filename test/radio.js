// Split an MP3 byte stream across HTTP reads. The mock sink checks every byte.
const { run } = require('./paint.js'), fs = require('fs');
const source = fs.readFileSync('phone/sys/radio.fth', 'latin1');
const code = `HEX
800 CONSTANT PIECE# 8 CONSTANT PIECES-MAX
VARIABLE BAD-PIECES VARIABLE SENT VARIABLE CALLS VARIABLE ERRORS VARIABLE LEFTOVER
: CHECK 0= IF 1 ERRORS +! THEN ;
: FAILED 2DROP -9 THROW ; ' FAILED CONSTANT R-ERROR
: PCM-LEFT LEFTOVER @ ;
: PCM ( a u -- )
  CALLS @ 0= IF DUP 4000 = CHECK ELSE DUP 800 > 0= CHECK THEN
  1 CALLS +! FOR COUNT SENT @ FF AND = CHECK 1 SENT +! NEXT DROP ;
${source.slice(source.indexOf('PIECE# PIECES-MAX'), source.indexOf(': RADIO-QUIT?'))}
0 SENT ! 0 CALLS ! 0 ERRORS ! 0 BAD-PIECES ! 1 LEFTOVER !
0 RADIO-USED ! 0 RADIO-BYTES ! 0 RADIO-GAPS !
S" audio/mpeg" RADIO-MPEG? CHECK S" audio/mp3" RADIO-MPEG? CHECK
S" audio/aac" RADIO-MPEG? 0= CHECK S" text/html" RADIO-MPEG? 0= CHECK
CREATE RAW 6000 ALLOT
: PATTERN RAW 6000 FOR DUP RAW - OVER C! 1+ NEXT DROP ; PATTERN
RAW 3FFF RADIO-FEED CALLS @ 0= CHECK
RAW 3FFF + 2 RADIO-FEED CALLS @ 1 = CHECK RADIO-USED @ 1 = CHECK
RAW 4001 + 10FF RADIO-FEED CALLS @ 3 = CHECK RADIO-GAPS @ 0= CHECK
0 LEFTOVER ! RADIO-SEND RADIO-GAPS @ 1 = CHECK
SENT @ 5100 = CHECK RADIO-BYTES @ SENT @ = CHECK
1 BAD-PIECES ! 1 RADIO-USED ! ' RADIO-SEND CATCH -9 = CHECK
CR ." RADIO " ERRORS @ . CR BYE`;
(async () => {
  for (const cpu of ['js','arm']) {
    const out = await run(cpu, 'radio', [], code, Buffer.alloc(4), 20000);
    if (!/RADIO 0 /.test(out)) throw Error(out.slice(-500));
    console.log('ok', cpu, 'MP3 MIME, startup buffering, fragmentation, tail, gaps, DSP rejection');
  }
})().catch(e => { console.error(e); process.exitCode = 1; });
