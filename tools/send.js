// send.js local=/path/on/phone ...: puts files on the phone's disk over USB, from the commander's prompt.
// The phone says # after every 64 bytes, counted from the end.
const fs=require('fs'),c=fs.constants;const sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{const fd=fs.openSync('/dev/cu.usbmodemFORTH1',c.O_RDWR|c.O_NOCTTY|c.O_NONBLOCK);const b=Buffer.alloc(65536);let heard='';
const drain=()=>{for(;;){try{const n=fs.readSync(fd,b);if(!n)break;heard+=b.toString('latin1',0,n)}catch{break}}return heard};
const slow=async s=>{for(const ch of s){fs.writeSync(fd,ch);await sleep(4)}};
const until=async(f,ms)=>{const t=Date.now();while(!f(drain())){if(Date.now()-t>ms)return false;await sleep(1)}return true};
const stop=async why=>{console.log('BAD ',why,JSON.stringify(heard.slice(-200)));fs.writeSync(fd,'\x03');await sleep(500);await slow(' ');process.exit(1)};
for(const l of [': GETF 16777216 OVER FOR BEGIN RAW-EVENT DUP 256 AND IF 255 AND ELSE DROP 0 THEN ?DUP UNTIL OVER C! 1+ R@ 1- 63 AND 0= IF 35 EMIT THEN NEXT DROP 16777216 SWAP ;',': SUM 2DUP 0 SWAP FOR OVER C@ + SWAP 1+ SWAP NEXT NIP ;']){await slow('DECIMAL '+l+'\r');await sleep(500);await slow(' ');await sleep(400)}
for(const a of process.argv.slice(2)){const[l,p]=a.split('=');const d=fs.readFileSync(l);let s=0;for(const x of d)s+=x;
heard='';await slow(`DECIMAL ${d.length} GETF CR SUM . S" ${p}" WRITE-FILE ." written"\r`);await sleep(300);
for(let i=0;i<d.length;){const n=(d.length-i)%64||64;heard='';fs.writeSync(fd,d,i,n);i+=n;if(!await until(h=>h.includes('#'),1500))await stop(`${p} at ${i} of ${d.length}`)}
if(!await until(h=>h.includes('written'),5000))await stop(p);
const ok=heard.includes('\n'+s+' ');console.log(ok?'ok  ':'BAD ',p,d.length,'sum',s);if(!ok)process.exit(1);await sleep(200);await slow(' ');await sleep(500)}
fs.closeSync(fd);process.exit(0)})();
