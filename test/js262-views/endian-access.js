const buffer = new ArrayBuffer(35);
const bytes = new Uint8Array(buffer);
const view = new DataView(buffer, 1, 33);
view.setUint32(0, 0x89abcdef, true);
view.setUint32(4, 0x12345678);
view.setInt16(9, -291, true);
view.setInt16(11, -564, false);
view.setInt8(13, -2);
view.setUint8(14, 253, true);
view.setFloat32(15, -0, true);
view.setFloat64(25, 1 / 8, true);

print(bytes.slice(0, 16).join(","));
print(view.getUint32(0, true).toString(16), view.getUint32(0).toString(16));
print(view.getInt32(0, true), view.getUint32(4, false).toString(16));
print(view.getInt16(9, true), view.getInt16(11), view.getInt8(13), view.getUint8(14));
print(Object.is(view.getFloat32(15, true), -0), view.getFloat64(25, true));
view.setFloat64(16, -0.75);
print(view.getFloat64(16), view.getFloat64(25, true));

let calls = [];
try {
  view.setUint32({ valueOf() { calls.push("offset"); return 30; } },
    { valueOf() { calls.push("value"); return 0; } }, true);
} catch (error) {
  print(error.name, calls.join(","));
}

const raw = new DataView(new ArrayBuffer(8));
const double = new Float64Array(raw.buffer);
raw.setFloat64(0, -0, true);
print(Object.is(raw.getFloat64(0, true), -0), Object.is(double[0], -0));
raw.setFloat64(0, -0, false);
print(Object.is(raw.getFloat64(0, false), -0));

function writeFloatBits(high, low) {
  raw.setUint32(0, low, true);
  raw.setUint32(4, high, true);
}
for (const [high, low] of [[0xfff00000, 1], [0x7fffffff, 1], [0xffffffff, 0xffffffff]]) {
  writeFloatBits(high, low);
  print(Number.isNaN(raw.getFloat64(0, true)), Number.isNaN(double[0]));
}
writeFloatBits(0xfff00000, 0);
print(raw.getFloat64(0, true) === -Infinity, double[0] === -Infinity);
writeFloatBits(0, 1);
print(raw.getFloat64(0, true) === Number.MIN_VALUE, double[0] === Number.MIN_VALUE);
