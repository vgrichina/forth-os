// look.js [n]: the phone's text screen, n times, over the live prompt
const fs=require('fs'),c=fs.constants,sleep=ms=>new Promise(r=>setTimeout(r,ms));
(async()=>{const fd=fs.openSync('/dev/cu.usbmodemFORTH1',c.O_RDWR|c.O_NOCTTY|c.O_NONBLOCK),b=Buffer.alloc(65536);let h='';
const drain=()=>{for(;;){try{const n=fs.readSync(fd,b);if(!n)break;h+=b.toString('latin1',0,n)}catch{break}}};
const send=async(s,ms)=>{for(const x of s){fs.writeSync(fd,x);await sleep(4)}const t=Date.now();while(Date.now()-t<ms){drain();await sleep(5)}};
const m={0xb3:'│',0xdb:'█',0xfa:'·',0xdc:'▄',0xdf:'▀',0xc4:'─',0xf8:'°',0xcd:'═',0xba:'║',0xc9:'╔',0xbb:'╗',0xc8:'╚',0xbc:'╝'};
await send('\r( tool ) DECIMAL : ROWS. 25 FOR 13 EMIT 10 EMIT 80 FOR 25 R> R@ SWAP >R - 160 * 80 R@ - 2* + VGA + C@ 32 MAX EMIT NEXT NEXT ;\r',500);
for(let i=0;i<(+process.argv[2]||1);i++){h='';await send('ROWS.\r',1200);console.log(h.split('\r\n').slice(1,27).map(l=>[...l].map(x=>m[x.charCodeAt(0)]||(x<'\x7f'?x:'?')).join('').trimEnd()).join('\n'))}
process.exit(0)})();
