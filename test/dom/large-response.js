// PAGES=./dom/large-response.js node test/dom.js arm large-response
const size = 1024 * 1024;
module.exports = [{
  name: 'large-response',
  html: `<!doctype html><title>Large response</title><script>
(async () => {
  const reserve = globalThis.reserve = [];
  try { for (;;) reserve.push(new Uint8Array(512 * 1024)); }
  catch (e) { console.log("filled", e.name); }
  try { await fetch("large.txt"); }
  catch (e) { console.log("rejected", e.name); }
  reserve.length = 0;
  console.log("retry", (await (await fetch("large.txt")).text()).length);
})().catch(e => console.log("failed", e.name, e.message));
</script>`,
  files: { 'large.txt': 'a'.repeat(size) },
  ms: 3500,
  want: ['filled RangeError', 'rejected TypeError', 'retry ' + size],
}];
