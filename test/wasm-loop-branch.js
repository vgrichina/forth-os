// Verify Wasm loop backedges in the generated ARM64 words and execute the legacy ABI.
const assert = require('node:assert/strict');
const { run } = require('./paint');

const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const stock = process.env.STOCK === '1';
const unsignedLeb = n => n < 128 ? [n] : [128 | (n & 127), ...unsignedLeb(n >>> 7)];
const section = (id, bytes) => [id, ...unsignedLeb(bytes.length), ...bytes];
const increment = [0x20, 1, 0x41, 3, 0x6a, 0x21, 1];
const decrement = [0x20, 0, 0x41, 1, 0x6b, 0x22, 0];
const iterate = (code, predicate, nested = false) => [1, 1, 0x7f, 0x03, 0x40,
  ...increment, ...(nested ? [0x02, 0x40] : []), ...code, ...predicate,
  0x0d, Number(nested), ...(nested ? [0x0b] : []), 0x0b, 0x20, 1, 0x0b];
const fixtures = [
  { kind: 'cbnz', code: iterate(decrement, []),
    args: [1, 2, 1022, 1023, 1024, 1025, 2047, 2048, 2049, 2500, 65535] },
  { kind: 'b.gt', code: iterate(decrement, [0x41, 0, 0x4a], true), args: [1, 2, 2500] },
  { kind: 'cbz', code: iterate([0x20, 0, 0x41, 1, 0x73, 0x22, 0], [0x45]), args: [0, 1] },
  // A forward conditional branch must still move the block argument down.
  { code: [0, 0x02, 0x7f, 0x41, 0, 0x41, 7, 0x20, 0, 0x0d, 0,
    0x1a, 0x1a, 0x41, 9, 0x0b, 0x0b], args: [0, 1] },
  { code: [0, 0x02, 0x7f, 0x41, 7, 0x20, 0, 0x0e, 1, 0, 0, 0x0b, 0x0b], args: [0, -1] },
  { code: [0, 0x41, 12, 0x0f, 0x0b], args: [0] },
  // A forward br_if exits the block, and br reenters the loop.
  { code: [1, 1, 0x7f, 0x02, 0x40, 0x03, 0x40, ...increment, ...decrement,
    0x45, 0x0d, 1, 0x0c, 0, 0x0b, 0x0b, 0x20, 1, 0x0b], args: [1, 2, 2500] },
  // Leave only a high-half bit set before i64.eqz, so width matters.
  { kind: 'cbz', wide: true, code: iterate([0x20, 0, 0x41, 1, 0x73, 0x22, 0],
    [0xad, 0x42, 32, 0x86, 0x50]), args: [0, 1] },
  // Reading the induction variable in the body rules out batching it.
  { kind: 'cbnz', code: iterate([0x20, 1, 0x20, 0, 0x73, 0x21, 1, ...decrement], []),
    args: [1, 1023, 1024, 2500] },
];
const wasm = Buffer.from([
  0, 97, 115, 109, 1, 0, 0, 0,
  ...section(1, [1, 0x60, 1, 0x7f, 1, 0x7f]),
  ...section(3, [fixtures.length, ...fixtures.map(() => 0)]),
  ...section(7, [fixtures.length, ...fixtures.flatMap((_, id) => [1, 48 + id, 0, id])]),
  ...section(10, [fixtures.length,
    ...fixtures.flatMap(({ code }) => [...unsignedLeb(code.length), ...code])]),
]);
const reference = new WebAssembly.Instance(new WebAssembly.Module(wasm)).exports;
const hex = n => '0' + (n >>> 0).toString(16);
const verifyRange = stock ? '' : `
CREATE TEST-LABEL 14 ALLOT
: PREPARE-BRANCH ( distance -- )
  WF-DRAFT WF-WRITE ! 1 WF-DEPTH ! 0 WF-FLOOR ! 0 WF-VMASK ! 0 WF-BRANCH-AT !
  WF-DRAFT SWAP - TEST-LABEL 8 + ! TEST-LABEL WF-COND-JUMP ;
100000 PREPARE-BRANCH
WF-BYTES 4 = CHECK WF-DRAFT @ 35800001 = CHECK
100004 PREPARE-BRANCH
WF-BYTES 8 = CHECK WF-DRAFT @ 34000041 = CHECK WF-DRAFT 4 + @ 17FBFFFE = CHECK
`;
const forth = `HEX
VARIABLE CHECKS
: CHECK ( flag -- ) 1 CHECKS +! 0= IF ." FAIL " CHECKS @ . CR BYE THEN ;
CREATE ARG 0 ,
DATA ${hex(wasm.length)} WASM-INSTANCE CONSTANT INSTANCE
: PRINT-CODE ( id abi -- )
  ." CODE " U. U. WF-BYTES 4 / FOR WF-DRAFT R@ 1- 4 * + @ U. NEXT CR ;
: PREPARE ( id -- xt ) DUP INSTANCE SWAP WASM-FUNCTION SWAP 0 PRINT-CODE ;
: RUN-ONCE ( xt argument result watchdog-left -- xt )
  >R >R ARG ! DUP >R ARG 1 0 0 R> WASM-RUN R> = CHECK WF-BUDGET @ R> = CHECK ;
${fixtures.map(({ args }, id) => `${id} PREPARE\n${args.map(value =>
  `${hex(value)} ${hex(reference[id](value))} ${hex(1024 - Math.floor(Math.max(0, value) / 1024))} RUN-ONCE`).join('\n')}\nDROP`).join('\n')}
INSTANCE 0 WASM-FUNCTION CONSTANT BATCH
: EXHAUST 0 ARG ! ARG 1 0 0 BATCH WASM-RUN DROP ;
' EXHAUST CATCH -458 = CHECK
BATCH 1 3 400 RUN-ONCE DROP
${fixtures.map((_, id) => `${id} WF-CHAIN-COMPILE ${id} 1 PRINT-CODE`).join('\n')}
${verifyRange}
." PASS Wasm loop branches" CR BYE`;

function decodeBackedges(words) {
  return words.flatMap((word, at) => {
    const compareZero = (word & 0x7e000000) === 0x34000000;
    const conditional = (word & 0xff000010) === 0x54000000;
    const unconditional = (word & 0xfc000000) === 0x14000000;
    if (!compareZero && !conditional && !unconditional) return [];
    const delta = unconditional ? (word << 6) >> 6 : (word << 8) >> 13;
    if (delta >= 0) return [];
    const conditions = ['eq', 'ne', 'hs', 'lo', 'mi', 'pl', 'vs', 'vc', 'hi', 'ls', 'ge', 'lt', 'gt', 'le'];
    let kind = 'b';
    if (conditional) kind = `b.${conditions[word & 15]}`;
    if (compareZero) kind = word & 0x01000000 ? 'cbnz' : 'cbz';
    return [{ kind, wide: compareZero && word >>> 31 === 1, to: at + delta, target: words[at + delta], delta }];
  });
}

run('arm', 'wasm-loop-branch', [compiler], forth, wasm, 20000).then(out => {
  assert.match(out, /PASS Wasm loop branches/, out);
  const codes = [...out.matchAll(/^CODE (.*)$/gm)];
  assert.equal(codes.length, 2 * fixtures.length);
  for (const [, line] of codes) {
    const [abi, id, ...words] = line.trim().split(/\s+/).map(n => Number.parseInt(n, 16));
    const backedges = decodeBackedges(words.reverse());
    if (id === 0 && !stock) {
      // One narrow arithmetic operation plus the batch decrement and
      // conditional branch. The other backward jumps start a batch or
      // take the checkpoint if no fuel remains on entry.
      assert.deepEqual(backedges.map(row => row.kind), ['b.ne', 'cbnz', 'b']);
      const [next, start, checkpoint] = backedges;
      assert.equal(next.to, start.to);
      assert.equal(next.delta, -2);
      assert.equal(words[next.to + 1], 0x71000610, 'subs w16,w16,#1');
      assert.equal(next.to % 2, 0, 'align first arithmetic instruction to 8 bytes');
      const prefix = words[next.to - 1] === 0xd503201f ? 3 : 2;
      assert.equal(words[next.to - prefix], abi ? 0x5100079c : 0x51000508, 'reserve checkpoint');
      assert.equal(checkpoint.to, next.to + 4);
      continue;
    }
    const foldedKind = fixtures[id].kind;
    const kinds = id === 6 ? ['b'] : [];
    if (foldedKind) kinds.push(stock ? 'b' : foldedKind);
    if (kinds.length && !stock) {
      const resume = backedges.pop();
      assert.equal(resume.kind, 'b');
      assert.equal(resume.to, backedges[0].to + 2, 'resume after watchdog test');
      assert.equal(words[resume.to - 1] & 0xff00001f, 0x54000000, 'b.eq to cold checkpoint');
    }
    assert.deepEqual(backedges.map(row => row.kind), kinds, `ABI ${abi}, function ${id}`);
    for (const edge of backedges) {
      assert.equal(edge.target, abi ? 0x7100079c : stock ? 0xb9410c10 : 0x71000508);
      assert.equal(edge.wide, !stock && Boolean(fixtures[id].wide));
    }
    console.log(`ABI ${abi} function ${id}: ${words.length} instructions, ${backedges.map(({ kind, delta }) => `${kind} ${delta * 4}`).join(', ') || 'no backedge'}`);
  }
  console.log('PASS Wasm loop branches');
}).catch(error => { console.error(error); process.exitCode = 1; });
