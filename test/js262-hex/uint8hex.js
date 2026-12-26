const u = Uint8Array.fromHex("00AbFf");
print(Object.getOwnPropertyNames(Uint8Array.prototype).sort().join());
print(u.join(), u.toHex(), Uint8Array.fromHex("").length);
const view = u.subarray(1, 2);
print(JSON.stringify(view.setFromHex("1277zz")), u.toHex());
const a = new Uint8Array(3);
for (const s of ["ab0", "abzz", "0x", "\uFF11\uFF12"]) {
  a.fill(0);
  try { a.setFromHex(s); } catch (e) { print(e.name, a.toHex()); }
}
for (const f of [() => Uint8Array.fromHex(123), () => Uint8Array.fromHex("0z"),
  () => Uint8Array.prototype.toHex.call(new Uint8ClampedArray(1)),
  () => Uint8Array.prototype.setFromHex.call({length: 1}, "00")]) {
  try { f(); } catch (e) { print(e.name); }
}
class U extends Uint8Array {}
print(Object.getPrototypeOf(U.fromHex("ef")) === Uint8Array.prototype, new U([18]).toHex());
