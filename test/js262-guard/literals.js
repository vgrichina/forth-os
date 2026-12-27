function contains(x) {
  return ["", "abba", "café", "雪", "0123456789012345678901234567890123456789"].includes(x);
}
function large(x) {
  return ["", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12",
    "13", "14", "15", "16", "17", "18", "19", "20", "21", "22", "23", "24",
    "25", "26", "27", "28", "29", "30", "31", "32", "33", "34"].includes(x);
}
const first = "01234567890123456789", rope = first + first;
const got = ["", "abba", "abab", "cafe", "café", "雪", rope, rope + "9",
  Symbol("café"), {toString(){throw Error("converted");}}].map(contains);
got.push(large("33"), large("99"));
const original = Array.prototype.includes;
try {
  Object.defineProperty(Array.prototype, "includes", {
    configurable: true,
    get() {
      return function(x) { return this.length + ":" + x; };
    }
  });
  got.push(contains("café"));
} finally {
  Object.defineProperty(Array.prototype, "includes",
    { configurable: true, writable: true, value: original });
}
got.push(contains("café"));
print(got.join("|"));
