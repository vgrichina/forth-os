// PAGES=./dom/canvas-drawimage.js node test/dom.js js arm drawimage-source
module.exports = [{
  name: 'drawimage-source',
  html: `<!doctype html><title>Image source</title><canvas id="source" width="2" height="2"></canvas><canvas id="target" width="8" height="8"></canvas>
<script>
const s = document.getElementById("source"), d = document.getElementById("target").getContext("2d");
s.getContext("2d").fillRect(0, 0, 2, 2);
s.valueOf = () => { throw new Error("drawImage coerced its source to a number"); };
d.imageSmoothingEnabled = false;
d.drawImage(s, 1, 1, 6, 6);
console.log(d.getImageData(5, 5, 1, 1).data.join(","));
</script>`,
  want: ['0,0,0,255'],
  spent: 60000,
}];
