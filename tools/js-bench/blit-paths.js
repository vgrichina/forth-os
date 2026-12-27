// Exercise a row-strided surface conversion in an isolated browser page.
// Each pass visits exactly 16,384 pixels. Only the tested loop is timed.
(function () {
  'use strict';
  const width = 128, height = 128, n = width * height;
  const input = new Uint32Array(n), out = new Uint32Array(n);
  for (let i = 0; i < n; i++) input[i] = Math.imul(i + 3, 0x61c88647) >>> 0;
  function convert(src, dst, w, h, options) {
    w |= 0;
    h |= 0;
    const words = new Uint32Array(dst.buffer, dst.byteOffset, w * h);
    for (let y = 0; y < h; y++) {
      const row = new Uint32Array(src.buffer, src.byteOffset + y * w * 4, w);
      const start = y * w;
      for (let x = 0; x < w; x++) {
        const v = row[x];
        words[start + x] = (options.keep ? v & 0xff000000 : 0xff000000) |
          (v & 0xff00) | ((v & 255) << 16) | (v >>> 16 & 255);
      }
    }
  }
  function check(keep) {
    const from = new Uint8Array(input.buffer), to = new Uint8Array(out.buffer);
    for (let i = 0; i < from.length; i += 4) {
      if (from[i] !== to[i+2] || from[i+1] !== to[i+1] || from[i+2] !== to[i] ||
          (keep ? from[i+3] : 255) !== to[i+3]) throw Error('pixel ' + i / 4);
    }
  }
  const modes = [{}, {keep: true}, {keep: false}, Object.create({keep: true})];
  const times = modes.map(() => []);
  for (let k = 0; k < modes.length; k++) {
    const options = modes[k];
    convert(input, out, width, height, options);
    check(options.keep);
    for (let j = 0; j < 12; j++) {
      const start = performance.now();
      convert(input, out, width, height, options);
      times[k].push(Math.round((performance.now() - start) * 1000));
    }
    check(options.keep);
  }
  return 'BLIT ' + JSON.stringify(times);
})();
