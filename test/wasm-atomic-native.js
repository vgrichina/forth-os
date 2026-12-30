// AArch64 Wasm atomics run in the emulator without floating point enabled.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const widths = [4, 8, 1, 2, 1, 2, 4];
const parts = [], code = [];
const hex = value => '0' + BigInt.asUintN(32, BigInt(value)).toString(16);
const initial = 0x1122334475667788n;
const operand = 0xfedcba98f6f521a9n;

function signedLeb(value, bits) {
  const bytes = [];
  value = BigInt.asIntN(bits, value);
  for (;;) {
    const byte = Number(value & 127n);
    value >>= 7n;
    const done = value === 0n && !(byte & 64) || value === -1n && !!(byte & 64);
    bytes.push(byte | (done ? 0 : 128));
    if (done) return bytes;
  }
}

function addCase(op, variant, { miss = false, unaligned = false, over = false,
  alignError = false, high = false } = {}) {
  const width = widths[variant], bits = width * 8, offset = 4;
  const wide = [1, 4, 5, 6].includes(variant);
  const load = op < 0x17, store = op >= 0x17 && op < 0x1e;
  const family = Math.floor((op - 0x1e) / 7);
  const location = over ? 0x10000 - width - offset + 1 : unaligned ? 13 : 12;
  const constant = value => [wide ? 0x42 : 0x41, ...signedLeb(value, wide ? 64 : 32)];
  const body = [0, 0x20, 0]; // no extra locals; local.get 0
  if (family === 6) body.push(...constant(miss ? initial ^ 1n : initial));
  if (!load) body.push(...constant(operand));
  body.push(0xfe, op, Math.log2(width) + Number(alignError), offset);
  if (store) body.push(0x41, 0);
  else if (wide) {
    if (high) body.push(0x42, 32, 0x88); // i64.const 32; i64.shr_u
    body.push(0xa7); // i32.wrap_i64
  }
  body.push(0x0b);

  const at = parts.reduce((length, part) => length + part.length, 0);
  const bodyRange = `DATA ${hex(at)} + ${hex(body.length)}`;
  parts.push(Buffer.from(body));
  if (alignError) {
    code.push(bodyRange + ' BAD-ALIGN');
    return;
  }

  const old = BigInt.asUintN(bits, initial), value = BigInt.asUintN(bits, operand);
  const updated = [old + value, old - value, old & value, old | value, old ^ value,
    value, miss ? old : value][family] ?? (store ? value : old);
  const trap = over ? 0 : unaligned && width > 1 ? -4 : -1;
  const laneMask = (1n << BigInt(bits)) - 1n;
  const result = store ? 0n : high ? old >> 32n : old;
  const memory = trap === -1 ? (initial & ~laneMask) | (updated & laneMask) : initial;
  const args = [location, location + offset, trap, result, memory, memory >> 32n];
  code.push(`${bodyRange} ${args.map(hex).join(' ')} PROBE`);
  if ([0x10, 0x11, 0x17, 0x1e].includes(op) && !unaligned && !over && !miss && !high) {
    code.push(`${bodyRange} ${args.map(hex).join(' ')} PIN-PROBE`);
  }
}

for (let variant = 0; variant < widths.length; variant++) {
  for (let family = 0; family < 7; family++) addCase(0x1e + 7 * family + variant, variant);
  addCase(0x48 + variant, variant, { miss: true });
  addCase(0x48 + variant, variant, { unaligned: true });
  addCase(0x10 + variant, variant);
  addCase(0x17 + variant, variant);
}
for (const variant of [1, 4, 5, 6]) addCase(0x48 + variant, variant, { high: true });
addCase(0x1e, 0, { over: true });
addCase(0x48, 0, { alignError: true });
const forth = `HEX
50000000 PHYS CONSTANT BANK
VARIABLE HI VARIABLE LO VARIABLE WANT VARIABLE STATUS VARIABLE PLACE VARIABLE ADDRESS VARIABLE XT VARIABLE RUNS#
: ASSERT-TEST 0= IF ." ASSERT FAILED " RUNS# @ U. CR BYE THEN ;
: BUILD-TEST 1 1 WASM-BODY ;
: BUILD-PIN -1 WF-PIN ! 0 WF-HPIN-TRY ! 0 WF-HPIN# ! 0 WF-BANK ! 0 WF-CHAIN-ABI ! 0 WF-INLINE ! 1 1 WF-BUILD WF-PUBLISH ;
: BAD-ALIGN 1 RUNS# +! ['] BUILD-TEST CATCH -456 = ASSERT-TEST 2DROP ;
: RUN-PROBE
  1 RUNS# +!
  75667788 BANK PLACE @ + ! 11223344 BANK PLACE @ + 4 + !
  ADDRESS @ WF-LOCALS ! BANK 10000 WF-MEMORY
  WF-LOCALS XT @ EXECUTE
  WF-OK? STATUS @ = ASSERT-TEST STATUS @ -1 = IF WANT @ = ASSERT-TEST ELSE DROP THEN
  BANK PLACE @ + @ LO @ = ASSERT-TEST BANK PLACE @ + 4 + @ HI @ = ASSERT-TEST ;
: PROBE HI ! LO ! WANT ! STATUS ! PLACE ! ADDRESS ! BUILD-TEST XT ! RUN-PROBE ;
: PIN-PROBE HI ! LO ! WANT ! STATUS ! PLACE ! ADDRESS ! BUILD-PIN XT ! RUN-PROBE ;
${code.join('\n')}
DECIMAL ." PASS " RUNS# @ . CR BYE`;
run('arm', 'wasm-atomic-native', ['web/wasm.fth'], forth, Buffer.concat(parts), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, new RegExp(`PASS ${code.length}\\b`));
}).catch(error => { console.error(error); process.exitCode = 1; });
