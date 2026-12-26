#!/usr/bin/env node
// Verify CPU mip selection and the encoded Adreno sampler operands.
const { run } = require('./paint');
const { machine } = require('./glsla4');
const assert = require('node:assert/strict');
const files = ['web/glsl64.fth', 'web/glslpre.fth', 'web/glsl.fth', 'web/glsla4.fth', 'web/glslcpu.fth'];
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
const explicit = level => shader('#extension GL_EXT_shader_texture_lod : require\n' +
  `precision highp float; uniform sampler2D s; void main(){gl_FragColor=texture2DLodEXT(s,vec2(.25),${level}.);}`);
const biased = fragment('texture2D(s,vec2(.25),101.)');
const gpuCases = [
  ['sampler2D', 'texture2DLodEXT(s,vec2(.25,.5),2.)', [0.25,0.5], { lod: 2 }],
  ['samplerCube', 'textureCubeLodEXT(s,vec3(.25,.5,1.),2.)', [0.25,0.5,1], { lod: 2 }],
  ['sampler2D', 'texture2DGradEXT(s,vec2(.25,.5),vec2(.125,.25),vec2(.5,1.))',
    [0.25,0.5], { dx: [0.125,0.25], dy: [0.5,1] }],
  ['samplerCube', 'textureCubeGradEXT(s,vec3(.25,.5,1.),vec3(.125,.25,.5),vec3(.5,1.,2.))',
    [0.25,0.5,1], { dx: [0.125,0.25,0.5], dy: [0.5,1,2] }],
];
const gpuSources = gpuCases.map(([type, sample]) => shader('#extension GL_EXT_shader_texture_lod : require\n' +
  `precision highp float; uniform ${type} s; void main(){gl_FragColor=${sample};}`));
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
: WORDS. ( a n -- ) FOR DUP @ U. 4 + NEXT DROP CR ;
: GPU ( fragment length -- )
  1 GLSL-COMPILE NEED A4-SHADER
  ." @GPU " DUP 64 + @ U. CR DUP @ OVER 4 + @ 20 * WORDS.
  0 U. DUP 10 + @ SWAP 14 + @ WORDS. ;
3000000 1800000 GLSL-OPEN
${vertex} 0 GLSL-COMPILE NEED VERTEX !
PIX TARGET ! Z DEPTHS ! 8 WIDE ! 8 HIGH !
TEXTURE QUAD
${explicit(0)} FF0000FF TEST
${explicit(1)} FF00FF00 TEST
${biased} FF00FF00 TEST
${gpuSources.map(s => s + ' GPU').join('\n')}
." LOD OK " CR BYE
`;
run('arm', 'glsl-lod', files, code, Buffer.concat(sources)).then(out => {
  if (!out.includes('LOD OK')) process.stdout.write(out);
  assert.ok(out.includes('LOD OK'), 'CPU mip selections');
  const programs = Array.from(out.matchAll(/@GPU\s+([\dA-F]+)\s*\n([^\n]+)\n([^\n]+)/g));
  const words = line => line.trim().split(/\s+/).map(v => parseInt(v, 16));
  assert.equal(programs.length, gpuCases.length);
  programs.forEach(([, , asm, constants], i) => {
    const encoded = words(asm);
    const code = Array.from({ length: encoded.length / 2 }, (_, j) => encoded.slice(j * 2, j * 2 + 2));
    const [type, , coordinates, extra] = gpuCases[i];
    let samples = 0;
    machine({ code, consts: words(constants), units: [0] }, (_, known) => { known(0); known(1); }, () => 0,
      (unit, coord, cube, parameters) => {
        assert.equal(unit, 0);
        assert.equal(!!cube, type === 'samplerCube');
        assert.deepEqual(coord, coordinates);
        assert.deepEqual(parameters, extra);
        samples++;
        return [1, 0, 0, 1];
      });
    assert.equal(samples, 4);
  });
  console.log('Adreno explicit LOD and gradient operands OK');
}).catch(error => { console.error(error); process.exitCode = 1; });
