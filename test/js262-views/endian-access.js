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
