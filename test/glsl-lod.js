#!/usr/bin/env node
// Verify the CPU shader evaluator's mip selection without a browser or GPU.
const { run } = require('./paint');
const files = ['web/glsl64.fth', 'web/glslpre.fth', 'web/glsl.fth', 'web/glslcpu.fth'];
const hex = n => '0' + n.toString(16);
const sources = [];
let length = 0;
function shader(source) {
  const bytes = Buffer.from(source, 'ascii');
  const argument = `DATA ${hex(length)} + ${hex(bytes.length)}`;
  sources.push(bytes);
  length += bytes.length;
  return argument;
}
const vertex = shader('attribute vec2 p; void main(){gl_Position=vec4(p,0.,1.);}');
const fragment = sample => shader('precision highp float; uniform sampler2D s; void main(){gl_FragColor=' + sample + ';}');
const explicit = level => fragment(`texture2DLodEXT(s,vec2(.25),${level}.)`);
const biased = fragment('texture2D(s,vec2(.25),101.)');
const code = `HEX
100 BUFFER PIX
80 BUFFER TEXELS
40 BUFFER Z
20 BUFFER POSITIONS
VARIABLE COLOR VARIABLE VERTEX VARIABLE FRAG VARIABLE PROGRAM
: FILL-COLOR ( p n color -- ) COLOR ! FOR COLOR @ OVER ! 4 + NEXT DROP ;
: TEXTURE
  TEXELS 10 FF0000FF FILL-COLOR
  TEXELS 40 + 4 FF00FF00 FILL-COLOR
  0 UNIT. >R TEXELS R@ ! 4 R@ 4 + ! 4 R@ 8 + ! 8014 R@ C + ! 1 R@ 10 + ! 1 R> 14 + ! ;
: QUAD
  BF800000 POSITIONS ! BF800000 POSITIONS 4 + !
  3F800000 POSITIONS 8 + ! BF800000 POSITIONS C + !
  BF800000 POSITIONS 10 + ! 3F800000 POSITIONS 14 + !
  3F800000 POSITIONS 18 + ! 3F800000 POSITIONS 1C + !
  POSITIONS 0 ATTR. ! 8 0 ATTR. 4 + ! 2 0 ATTR. 8 + ! ;
: NEED DUP 0= IF GLSL-LOG TYPE CR ." FAIL" BYE THEN ;
: TEST ( fragment length expected -- )
  >R 1 GLSL-COMPILE NEED FRAG !
  VERTEX @ FRAG @ GLSL-LINK NEED PROGRAM !
  PIX 100 ERASE PROGRAM @ CPU-PROGRAM DROP 5 0 4 PROGRAM @ CPU-DRAW
  PIX 90 + @ R> = 0= IF ." Wrong mip color " PIX 90 + @ . CR BYE THEN ;
3000000 1800000 GLSL-OPEN
${vertex} 0 GLSL-COMPILE NEED VERTEX !
PIX TARGET ! Z DEPTHS ! 8 WIDE ! 8 HIGH !
TEXTURE QUAD
${explicit(0)} FF0000FF TEST
${explicit(1)} FF00FF00 TEST
${biased} FF00FF00 TEST
." LOD OK " CR BYE
`;
run('arm', 'glsl-lod', files, code, Buffer.concat(sources)).then(out => {
  process.stdout.write(out);
  process.exitCode = out.includes('LOD OK') ? 0 : 1;
}).catch(error => { console.error(error); process.exitCode = 1; });
