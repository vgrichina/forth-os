// send.js local=/path/on/phone ...: puts files on the phone's disk over USB, whatever runs there.
// BYTE takes them straight from the USB buffer: EVENT would look at the buttons for each.
// USB-IN is its buffer: fat.fth has a BUF of its own, so we look behind that.
// The phone says # after every 64 bytes, counted from the end.
// ( tool ) keeps its words out of what CHANGES shows, see forth/source.fth
const fs=require('fs'),c=fs.constants;const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{const fd=fs.openSync('/dev/cu.usbmodemFORTH1',c.O_RDWR|c.O_NOCTTY|c.O_NONBLOCK);const b=Buffer.alloc(65536);let heard='';
const drain=()=>{for(;;){try{const n=fs.readSync(fd,b);if(!n)break;heard+=b.toString('latin1',0,n)}catch{break}}return heard};
const slow=async s=>{for(const ch of s){fs.writeSync(fd,ch);await sleep(4)}};
const until=async(f,ms)=>{const t=Date.now();while(!f(drain())){if(Date.now()-t>ms)return false;await sleep(1)}return true};
const stop=async why=>{console.log('BAD ',why,JSON.stringify(heard.slice(-200)));await sleep(3500);/* GETF gives up by itself */process.exit(1)};
for(const l of [': USB-BUF LATEST @ >R S" DEVICE" FIND LATEST ! S" BUF" FIND R> LATEST ! 2 SWAP 4 + @ EXECUTE ; USB-BUF CONSTANT USB-IN',
': BYTE TICKS BEGIN POLL 1 STAY ! TAKEN @ GOT @ < 0= WHILE TICKS OVER - HZ 3 * U< 0= IF 0 ASKING ! S" nothing came" ERROR THEN REPEAT DROP USB-IN TAKEN @ + C@ 1 TAKEN +! ;',
': GETF 1 ASKING ! 16777216 OVER FOR BYTE OVER C! 1+ R@ 1- 63 AND 0= IF 35 EMIT THEN NEXT DROP 16777216 SWAP 0 ASKING ! ;',
': SUM 2DUP 0 SWAP FOR OVER C@ + SWAP 1+ SWAP NEXT NIP ;']){await slow('( tool ) DECIMAL '+l+'\r');await sleep(500);await slow(' ');await sleep(400)}
for(const a of process.argv.slice(2)){const[l,p]=a.split('=');const d=fs.readFileSync(l);let s=0;for(const x of d)s+=x;
heard='';await slow(`DECIMAL ${d.length} GETF CR SUM . S" ${p}" WRITE-FILE ." written"\r`);await sleep(300);
for(let i=0;i<d.length;){const n=(d.length-i)%64||64;drain();heard='';fs.writeSync(fd,d,i,n);i+=n;if(!await until(h=>h.includes('#'),1500)||heard.length>9&&i<d.length)await stop(`${p} at ${i} of ${d.length}`)}
if(!await until(h=>h.includes('written'),5000))await stop(p);
const ok=heard.includes('\n'+s+' ');console.log(ok?'ok  ':'BAD ',p,d.length,'sum',s);if(!ok)process.exit(1);await sleep(200);await slow(' ');await sleep(500)}
fs.closeSync(fd);process.exit(0)})();
