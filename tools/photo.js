#!/usr/bin/env node
// node tools/photo.js: the source of the machine code in forth/photo.fth, of CURVE-ROW in forth/camera.fth and of LOOK-ROW in
// phone/new/rear.fth. Assembles it with clang and prints the CODE words
const {execFileSync}=require('child_process'),fs=require('fs'),T=require('os').tmpdir()+'/photo-asm';
const P=0x840, R=n=>[...Array(n).keys()], S='.8h', B='.16b';
// short: "op v1 v2 v3" with default arrangement .8h; anything with a . or [ stays
const h=s=>s.split(/;|\n/).map(l=>{l=l.trim();if(!l||/^\w+:$/.test(l))return l;if(/^(ldr|ldur|str|ldp|stp|fmov|dup|ld\d|st\d|b\.|.*\.)/.test(l))return l;return l.replace(/\bv(\d+)\b(?!\.)/g,'v$1.8h')}).join('\n');
const STRIDE=(d,s,m)=>`and ${d},${s},${m}; add ${d},${d},${d},lsl #2; add ${d},${d},${d},lsl #5; lsl ${d},${d},#6;`;
const words={};
// x0: 0 from, 4 row mask, 8 u, C v, 10 dv, 14 umax, 18 vmax, 1C old, 20 dx, 24 to, 28 squares, 2C blocks, 30 a, 34 b
words.BRING=`add x0,x20,x22; ldp w1,w2,[x0]; add x1,x20,x1; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; ldp w7,w8,[x0,#24]; add x8,x20,x8; ldp w9,w10,[x0,#32]; add x10,x20,x10; ldp w11,w12,[x0,#40]; add x11,x20,x11;
ldp w14,w15,[x0,#48]; scvtf s30,w14,#9; scvtf s31,w15; dup v30.4s,v30.s[0]; dup v31.4s,v31.s[0]; movi v29.8h,#0; lsl w13,w12,#4; sub w13,w13,#16;
1: asr w14,w3,#16; cmp w14,w6; csel w14,w14,w6,lt; bic w14,w14,w14,asr #31; asr w15,w4,#16; cmp w15,w7; csel w15,w15,w7,lt; bic w15,w15,w15,asr #31;
ubfx w16,w3,#1,#15; dup v0.8h,w16; ubfx w16,w4,#1,#15; dup v1.8h,w16; add x14,x1,x14,lsl #1; add w16,w15,#1;
${STRIDE('w15','w15','w2')} ${STRIDE('w16','w16','w2')} add x15,x15,x14; add x14,x16,x14; add x17,x15,#2; add x0,x14,#2;
cmp w9,w13; csel w16,w9,w13,lt; bic w16,w16,w16,asr #31; add x16,x8,x16,lsl #1;
`+[0,1].map(z=>R(4).map(k=>{const o=k*P+16*z;return h(`ldr q2,[x15,#${o}]; ldr q3,[x17,#${o}]; ldr q4,[x14,#${o}]; ldr q5,[x0,#${o}]; sqsub v3,v3,v2; sqsub v5,v5,v4; sqrdmulh v3,v3,v0; sqrdmulh v5,v5,v0; add v2,v2,v3; add v4,v4,v5; sqsub v4,v4,v2; sqrdmulh v4,v4,v1; add v2,v2,v4; ldr q${20+k},[x16,#${o}]; sqsub v${16+k},v2,v${20+k}; str q${16+k},[x10,#${o}]`)+'\n'}).join('')+
 h(`shadd v20,v20,v21; shadd v22,v22,v23; shadd v20,v20,v22; smax v20,v20,v29; uaddlp v20.4s,v20.8h; ucvtf v20.4s,v20.4s; mov v21.16b,v31.16b; fmla v21.4s,v20.4s,v30.4s; frsqrte v21.4s,v21.4s; fcvtzs v21.4s,v21.4s,#19; sqxtn v21.4h,v21.4s; zip1 v21,v21,v21`)+'\n'+
 R(4).map(k=>h(`sqrdmulh v${16+k},v${16+k},v21; sqshl v${16+k},v${16+k},#6; sqdmulh v${16+k},v${16+k},v${16+k}`)+(k?h(`\nuqadd v16,v16,v${16+k}`):'')+'\n').join('')+'str q16,[x11],#16;\n').join('')+
 `add w3,w3,#256,lsl #12; add w4,w4,w5; add w9,w9,#16; add x10,x10,#32; subs w12,w12,#1; b.ne 1b; ldr w22,[x23],#4`;
// x0: 0 five rows of squares, 14 differences, 18 old, 1C dx, 20 new, 24 blocks, 28 tables: 16 limits, 16 parts
words['LEARN-ROW']=`add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; ldp w8,w9,[x0,#24]; ldp w10,w12,[x0,#32]; add x1,x20,x1; add x2,x20,x2; add x3,x20,x3; add x4,x20,x4; add x5,x20,x5; add x6,x20,x6; add x8,x20,x8; add x10,x20,x10; ldr w7,[x0,#40]; add x7,x20,x7;
ldp q28,q29,[x7]; ldp q30,q31,[x7,#32]; movi v27.8h,#1,lsl #8; movi v26.16b,#2; movi v25.8h,#128; movi v24.8h,#16,lsl #8; lsl w13,w12,#4; sub w13,w13,#16;
`+(()=>{const col=d=>h(`ldr q${d},[x1],#16; ldr q22,[x2],#16; uqadd v${d},v${d},v22; ldr q22,[x3],#16; uqadd v${d},v${d},v22; ldr q22,[x4],#16; uqadd v${d},v${d},v22; ldr q22,[x5],#16; uqadd v${d},v${d},v22`)+'\n';
 const idx=(d,n)=>`sub v22,v${n},v25; ushr v22,v22,#8; mov v${d}.16b,v27.16b; mla v${d},v22,v26\n`;
 return col(1)+'mov v0.16b,v1.16b;\n1: cmp w9,w13; csel w16,w9,w13,lt; bic w16,w16,w16,asr #31; add x17,x8,x16,lsl #1;\n'+
 [0,1].map(z=>col(2)+h(`ext v3.16b,v0.16b,v1.16b,#12; ext v4.16b,v0.16b,v1.16b,#14; ext v5.16b,v1.16b,v2.16b,#2; ext v6.16b,v1.16b,v2.16b,#4; uqadd v3,v3,v1; uqadd v4,v4,v5; uqadd v3,v3,v6; uqadd v3,v3,v4; mov v0.16b,v1.16b; mov v1.16b,v2.16b;
 ldr q7,[x17,#${4*P+16*z}]; `+idx(16,7)+`tbl v16.16b,{v28.16b,v29.16b},v16.16b; uqsub v16,v16,v3; sqshl v16,v16,#3; sqrdmulh v7,v7,v16; add v7,v7,v27; smin v7,v7,v24; str q7,[x10,#${4*P+16*z}]; `+idx(16,7)+`tbl v16.16b,{v30.16b,v31.16b},v16.16b`)+'\n'+
 R(4).map(k=>{const o=k*P+16*z;return h(`ldr q${17+k},[x6,#${o}]; ldr q22,[x17,#${o}]; sqrdmulh v${17+k},v${17+k},v16; sqadd v${17+k},v${17+k},v22; str q${17+k},[x10,#${o}]`)+'\n'}).join('')).join('')+
 'add x6,x6,#32; add x10,x10,#32; add w9,w9,#16; subs w12,w12,#1; b.ne 1b; ldr w22,[x23],#4'})();
// ( from pitch to blocks -- ) two lines of red green .. and green blue .., 16 cells from 24 bytes each
words.UNPACK12=`ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x0,x1; add x2,x20,x2; movi v30.8h,#4,lsl #8; movi v31.16b,#15;
1: ld3 {v0.16b,v1.16b,v2.16b},[x0],#48; ld3 {v3.16b,v4.16b,v5.16b},[x1],#48;
`.replace(/#48/g,'#48')+h(`shl v6.16b,v2.16b,#4; bic v7.16b,v2.16b,v31.16b; shl v16.16b,v5.16b,#4; bic v17.16b,v5.16b,v31.16b`)+'\n'+
 [[6,0],[7,1],[16,3],[17,4]].map(([l,u],k)=>`zip1 v18.16b,v${l}.16b,v${u}.16b; zip2 v19.16b,v${l}.16b,v${u}.16b; uhsub v18.8h,v18.8h,v30.8h; uhsub v19.8h,v19.8h,v30.8h; str q18,[x2,#${k*P}]; str q19,[x2,#${k*P+16}];`).join('\n')+
 `\nadd x2,x2,#32; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
// the same from 10 bits: 20 bytes a line; tables: which bytes, shifts
const ten=(a,n)=>h(`ld1 {v0.16b},[${a}],x5; tbl v${n}.16b,{v0.16b},v28.16b; tbl v1.16b,{v0.16b},v29.16b; ushl v1,v1,v30; bit v${n}.16b,v1.16b,v31.16b; uhsub v${n},v${n},v27`)+'\n';
words.UNPACK10=`ldp w2,w1,[x23],#8; ldr w0,[x23],#4; ldr w4,[x23],#4; add x4,x20,x4; add x0,x20,x0; add x1,x0,x1; add x2,x20,x2; ldp q28,q29,[x4]; ldp q30,q31,[x4,#32]; movi v27.8h,#4,lsl #8; mov x5,#10;
1: `+ten('x0',2)+ten('x0',3)+ten('x0',4)+ten('x0',5)+ten('x1',6)+ten('x1',7)+ten('x1',16)+ten('x1',17)+
 [[2,3,0],[4,5,16],[6,7,2*P],[16,17,2*P+16]].map(([a,b,o])=>`uzp1 v18.8h,v${a}.8h,v${b}.8h; uzp2 v19.8h,v${a}.8h,v${b}.8h; str q18,[x2,#${o}]; str q19,[x2,#${o+P}];`).join('\n')+
 `\nadd x2,x2,#32; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
// ( from to blocks -- ) 4 rows to one, a fourth as wide: the average of 64
words.SMALL=`ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; mov x5,#10560; add x2,x0,x5; add x3,x2,x5; add x4,x3,x5;
1: `+['x0','x2','x3','x4'].map((x,r)=>[0,1].map(z=>h(`ldr q0,[${x},#${16*z}]; ldr q1,[${x},#${P+16*z}]; ldr q2,[${x},#${2*P+16*z}]; ldr q3,[${x},#${3*P+16*z}]; shadd v0,v0,v1; shadd v2,v2,v3; shadd v0,v0,v2; ${r?'sadalp':'saddlp'} v${4+z}.4s,v0.8h`)).join('\n')+`\nadd ${x},${x},#32;`).join('\n')+
 `\naddp v4.4s,v4.4s,v5.4s; rshrn v4.4h,v4.4s,#4; str d4,[x1],#8; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
// ( a blocks -- ) each with its right and its lower neighbour: no frequency that the next size cannot show
words.SMOOTH=`ldr w0,[x23],#4; add x0,x20,x0; add x1,x0,#512;
1: `+h(`ldr q0,[x0]; ldur q1,[x0,#2]; ldr q2,[x1],#16; ldur q3,[x1,#-14]; shadd v0,v0,v1; shadd v2,v2,v3; shadd v0,v0,v2; str q0,[x0],#16`)+`\nsubs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
// ( old new fu fv to -- ) 24 x 24 of the small ones: how much further, and how sure
words.LEAN=`ldp w1,w0,[x23],#8; dup v1.8h,w1; dup v0.8h,w0; ldp w2,w1,[x23],#8; add x1,x20,x1; add x2,x20,x2; add x0,x20,x22; sub x5,x1,#512; add x6,x1,#512; add x7,x2,#512; mov w3,#24; `+R(6).map(i=>`movi v${20+i}.16b,#0;`).join(' ')+`
1: mov w4,#3;
2: `+h(`ldur q2,[x1,#-2]; ldur q3,[x1,#2]; shsub v2,v3,v2; ldr q3,[x5],#16; ldr q4,[x6],#16; shsub v3,v4,v3;
ldr q4,[x2]; ldur q5,[x2,#2]; sqsub v5,v5,v4; sqrdmulh v5,v5,v0; add v4,v4,v5; ldr q5,[x7]; ldur q6,[x7,#2]; sqsub v6,v6,v5; sqrdmulh v6,v6,v0; add v5,v5,v6; sqsub v5,v5,v4; sqrdmulh v5,v5,v1; add v4,v4,v5; ldr q5,[x1],#16; sqsub v4,v4,v5`)+`
add x2,x2,#16; add x7,x7,#16;
`+[['sshll','4h'],['sshll2','8h']].map(([s,a])=>[2,3,4].map(v=>`${s} v${v+3}.4s,v${v}.${a},#0; scvtf v${v+3}.4s,v${v+3}.4s;`).join(' ')+` fmla v20.4s,v5.4s,v5.4s; fmla v21.4s,v5.4s,v6.4s; fmla v22.4s,v6.4s,v6.4s; fmla v23.4s,v5.4s,v7.4s; fmla v24.4s,v6.4s,v7.4s; fmla v25.4s,v7.4s,v7.4s;`).join('\n')+`
subs w4,w4,#1; b.ne 2b; `+['x1','x2','x5','x6','x7'].map(x=>`add ${x},${x},#464;`).join(' ')+` subs w3,w3,#1; b.ne 1b;
`+R(6).map(i=>`faddp v${20+i}.4s,v${20+i}.4s,v${20+i}.4s; faddp s${20+i},v${20+i}.2s;`).join(' ')+`
fmul s16,s20,s22; fmsub s16,s21,s21,s16; fmov s17,#1.0; fadd s16,s16,s17; fmul s2,s21,s24; fnmsub s2,s22,s23,s2; fneg s2,s2; fdiv s2,s2,s16; fmul s3,s21,s23; fnmsub s3,s20,s24,s3; fneg s3,s3; fdiv s3,s3,s16; fadd s4,s20,s22; fdiv s4,s4,s16; fmul s4,s4,s25;
fcvtzs w1,s2,#16; fcvtzs w2,s3,#16; fcvtzs w3,s4,#7; stp w1,w2,[x0]; str w3,[x0,#8]; ldr w22,[x23],#4`;
// ( a n k -- ) n x 8 numbers times k/1000h
words['TIMES-ROW']=`ldp w1,w0,[x23],#8; add x0,x20,x0; dup v1.8h,w22;
1: ldr q0,[x0]; smull v2.4s,v0.4h,v1.4h; smull2 v3.4s,v0.8h,v1.8h; sqrshrn v2.4h,v2.4s,#12; sqrshrn2 v2.8h,v3.4s,#12; str q2,[x0],#16; subs w1,w1,#1; b.ne 1b; ldr w22,[x23],#4`;
const bend=(y,x,t)=>h(`sqrdmulh v${t}.8h,v${x}.8h,v15.h[0]; sub v${y},v26,v${t}; sqrdmulh v${x},v${x},v${x}; sqrdmulh v${t}.8h,v${x}.8h,v15.h[1]; sub v${y},v${y},v${t}; sqrdmulh v${x},v${x},v${x}; sqrdmulh v${x},v${x},v${x}; sqrdmulh v${t}.8h,v${x}.8h,v15.h[2]; sub v${y},v${y},v${t}; sqrdmulh v${x},v${x},v${x}; sqrdmulh v${x},v${x},v${x}; sqrdmulh v${t}.8h,v${x}.8h,v15.h[3]; sqsub v${y},v${y},v${t}`)+'\n';
// ( even odd to film blocks -- ) film: gains of both, 0, 0, the curve
words['CURVE-ROW']=`ldp w4,w2,[x23],#8; ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x2; add x4,x20,x4; ldr d14,[x4]; ldr d15,[x4,#8]; movi v31.8h,#0; mvni v26.8h,#128,lsl #8; movi v27.8h,#125,lsl #8; movi v28.16b,#255; ushr v28.8h,v28.8h,#8; add v27.8h,v27.8h,v28.8h;
1: ldp q0,q2,[x0],#32; ldp q1,q3,[x1],#32;
`+[0,1,2,3].map(v=>h(`sqrdmulh v${v}.8h,v${v}.8h,v14.h[${v&1}]; sqshl v${v},v${v},#3; sqsub v${v},v27,v${v}; smax v${v},v${v},v31`)+'\n'+bend(16+v,v,20)).join('')+`st2 {v16.8h,v17.8h},[x2],#32; st2 {v18.8h,v19.8h},[x2],#32; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
// ( row film to blocks -- ) the rear camera's: gains, matrix, curve
const matrix=(r,b,g,o,t)=>o.map((x,i)=>`sqrdmulh v${x}.8h,v${r}.8h,v13.h[${2*i}]; sqrdmulh v${t}.8h,v${b}.8h,v13.h[${2*i+1}]; sqadd v${x}.8h,v${x}.8h,v${t}.8h; sqshl v${x}.8h,v${x}.8h,#3; sqadd v${x}.8h,v${x}.8h,v${g}.8h;`).join('');
const look=(l,w,t)=>l.map(y=>`sqrdmulh v${w}.8h,v${y}.8h,v${y}.8h; sqrdmulh v${t}.8h,v${w}.8h,v${y}.8h; sub v${w}.8h,v${w}.8h,v${t}.8h; ssra v${y}.8h,v${w}.8h,#1;`).join('');
words['LOOK-ROW']=`ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x1; add x2,x20,x2; ldp q12,q13,[x2]; ldr d15,[x2,#32]; movi v31.8h,#0; dup v27.8h,v12.h[4]; dup v29.8h,v12.h[5]; mvni v26.8h,#128,lsl #8;
1: `+[0,1].map(z=>`ldr q16,[x0,#${16*z}]; ldr q17,[x0,#${P+16*z}]; ldr q24,[x0,#${2*P+16*z}]; ldr q25,[x0,#${3*P+16*z}]; shadd v17.8h,v17.8h,v24.8h;`+[[16,1],[17,2],[25,3]].map(([v,i])=>`smax v${v}.8h,v${v}.8h,v31.8h; sqrdmulh v${v}.8h,v${v}.8h,v12.h[${i}]; sqshl v${v}.8h,v${v}.8h,#3;`).join('')+
 `sqshl v30.8h,v17.8h,v29.8h; sqsub v16.8h,v16.8h,v17.8h; sqsub v25.8h,v25.8h,v17.8h; sqrdmulh v16.8h,v16.8h,v30.8h; sqrdmulh v25.8h,v25.8h,v30.8h;`+matrix(16,25,17,[0+z,2+z,4+z],30)+'\n'+
 [0+z,2+z,4+z].map(v=>`smax v${v}.8h,v${v}.8h,v31.8h; uqsub v${v}.8h,v27.8h,v${v}.8h;\n`+bend(18+v,v,24)).join('')).join('')+look([18,19,20,21,22,23],24,25)+
 `sqrshrun v16.8b,v18.8h,#7; sqrshrun2 v16.16b,v19.8h,#7; sqrshrun v17.8b,v20.8h,#7; sqrshrun2 v17.16b,v21.8h,#7; sqrshrun v18.8b,v22.8h,#7; sqrshrun2 v18.16b,v23.8h,#7; movi v19.16b,#255; st4 {v16.16b-v19.16b},[x1],#64; add x0,x0,#32; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4`;
module.exports={words,bend,h,R,P};
const run=()=>{let out='';for(const [n,s] of Object.entries(words)){fs.writeFileSync(T+'.s','.text\n'+s.replace(/;/g,'\n')+'\n');try{execFileSync('clang',['-target','arm64-apple-macos','-c',T+'.s','-o',T+'.o'],{stdio:['ignore','ignore','pipe']})}catch(e){console.log(n,e.stderr.toString().split('\n').slice(0,12).join('\n'));process.exit(1)}
 const w=execFileSync('otool',['-t','-X',T+'.o'],{encoding:'utf8'}).trim().split(/\s+/).filter(x=>/^[0-9a-f]{8}$/.test(x)).map(x=>x.toUpperCase());
 out+=`CODE ${n}\n`+w.reduce((l,x,i)=>l+(i%12?' ':i?'\n  ':'  ')+x,'')+' ;\n'}process.stdout.write(out)};
if(require.main===module)run();else module.exports.run=run;
