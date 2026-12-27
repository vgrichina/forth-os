(function (root) {
  'use strict';

  function hash(values) {
    let x = 2166136261;
    for (let i = 0; i < values.length; i++) x = Math.imul(x ^ values[i], 16777619);
    return x >>> 0;
  }

  function pixels() {
    const width = 148, height = 204, stride = 154;
    const image = new Uint32Array(stride * 235);
    const rgba = new Uint32Array(width * height);
    for (let i = 0; i < image.length; i++) image[i] = Math.imul(i, 0x135495bd) ^ 0xabcdef01;
    return {
      work() {
        for (let row = 0; row < height; row++) {
          const bgra = new Uint32Array(image.buffer, ((11 + row) * stride + 3) * 4, width);
          const at = row * width;
          for (let col = 0; col < width; col++) {
            const value = bgra[col];
            rgba[at + col] = 0xff000000 | (value & 0xff00) | ((value & 0xff) << 16) | ((value >>> 16) & 0xff);
          }
        }
        return (rgba[0] ^ rgba[0x4242] ^ rgba[rgba.length - 1]) >>> 0;
      },
      verify() { return hash(rgba); },
    };
  }

  const callCount = 16000;
  function calls() {
    function step(x, add, key, tag) { return ((x + add + this.bias) ^ key) + tag | 0; }
    function forward(...args) { return step.apply(this, args); }
    const target = { bias: 41, step, forward };
    return {
      direct() {
        let x = 0x12345678;
        for (let i = 0; i < callCount; i++) x = target.step(x, i & 15, 0x87654321, i);
        return x >>> 0;
      },
      rest() {
        let x = 0x12345678;
        for (let i = 0; i < callCount; i++) x = target.forward(x, i & 15, 0x87654321, i);
        return x >>> 0;
      },
    };
  }

  const instructions = 12000;
  function dispatch() {
    const code = new Uint8Array(instructions * 4);
    const registers = new Int32Array(8);
    let seed = 22139;
    for (let i = 0; i < code.length; i++) {
      seed = Math.imul(seed, 1664525) + 1013904223 | 0;
      code[i] = seed >>> 24;
    }
    return {
      work() {
        for (let r = 0; r < 8; r++) registers[r] = r * 127 - 413;
        for (let pc = 0; pc < code.length; pc += 4) {
          const dest = code[pc + 1] & 7, source = code[pc + 2] & 7;
          const imm = code[pc + 3], a = registers[dest], b = registers[source];
          switch (code[pc] & 7) {
            case 0: registers[dest] = a + b; break;
            case 1: registers[dest] = a ^ (b + imm); break;
            case 2: registers[dest] = a << (imm & 7); break;
            case 3: registers[dest] = a - imm; break;
            case 4: registers[dest] = b > a ? b : a + 1; break;
            case 5: registers[dest] = (a >>> (imm & 7)) + b; break;
            case 6: registers[dest] = Math.imul(a, imm | 1) + b; break;
            case 7: registers[dest] = b ^ imm; break;
          }
        }
        return hash(registers);
      },
    };
  }

  const propertyCount = 20000;
  function properties() {
    const records = [];
    const prototype = { scale: 7 };
    for (let i = 0; i < 32; i++) {
      const record = Object.create(prototype);
      if (i & 1) record.group = 'odd';
      record.x = i * 37;
      record.y = i ^ 239;
      record.result = 0;
      records.push(record);
    }
    return {
      work() {
        let result = 47;
        for (let i = 0; i < propertyCount; i++) {
          const record = records[i & 31];
          record.result = record.x + (record.y ^ i) + record.scale;
          result = ((result << 5) | (result >>> 27)) ^ record.result;
        }
        return result >>> 0;
      },
    };
  }

  const kernels = [
    { name: 'pixels', units: 148 * 204, unit: 'pixels', setup: pixels, expected: 4291118827, image: 885735108 },
    { name: 'direct', units: callCount, unit: 'calls', setup: () => ({ work: calls().direct }), expected: 292191352 },
    { name: 'rest', units: callCount, unit: 'calls', setup: () => ({ work: calls().rest }), expected: 292191352 },
    { name: 'dispatch', units: instructions, unit: 'instructions', setup: dispatch, expected: 1201806500 },
    { name: 'properties', units: propertyCount, unit: 'records', setup: properties, expected: 578694546 },
  ];

  function median(values) {
    const sorted = values.slice().sort((a, b) => a - b);
    const middle = sorted.length >> 1;
    return sorted.length & 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  function measure(kernel, now, samples, minMs) {
    const { work, verify } = kernel.setup();
    function check(sum, calls) {
      if (sum !== (Math.imul(kernel.expected, calls) >>> 0)) throw Error(kernel.name + ' checksum ' + sum);
      if (verify && verify() !== kernel.image) throw Error(kernel.name + ' image checksum');
    }
    function batch(calls) {
      let sum = 0;
      const start = now();
      for (let call = 0; call < calls; call++) sum = (sum + work()) >>> 0;
      const elapsed = now() - start;
      check(sum, calls);
      if (!(elapsed >= 0)) throw Error('benchmark clock moved backwards');
      return elapsed;
    }
    for (let i = 0; i < 3; i++) check(work(), 1);
    let repeats = 1;
    while (Math.min(batch(repeats), batch(repeats)) < minMs && repeats < 16384) repeats *= 2;
    batch(repeats);
    batch(repeats);
    const sampleMs = [];
    for (let i = 0; i < samples; i++) sampleMs.push(batch(repeats));
    const perCall = sampleMs.map(value => value / repeats);
    const medianMs = median(perCall);
    if (!(medianMs > 0)) throw Error(kernel.name + ' samples below clock resolution');
    return { name: kernel.name, units: kernel.units, unit: kernel.unit, checksum: kernel.expected,
      imageChecksum: kernel.image, repeats, sampleMs, medianMs,
      madMs: median(perCall.map(value => Math.abs(value - medianMs))),
      minMs: Math.min(...perCall), maxMs: Math.max(...perCall) };
  }

  const options = root.JS_BENCH_OPTIONS || {};
  const samples = options.samples === undefined ? 7 : options.samples;
  const minMs = options.minMs === undefined ? 40 : options.minMs;
  if (!Number.isInteger(samples) || samples < 3 || samples > 31 || !(minMs >= 5 && minMs <= 200)) {
    throw Error('invalid benchmark samples or minimum duration');
  }
  const clock = typeof root.jsBenchNow === 'function' ? 'guest TICKS'
    : root.performance && typeof root.performance.now === 'function' ? 'performance.now' : 'Date.now';
  const now = clock === 'guest TICKS' ? root.jsBenchNow
    : clock === 'performance.now' ? () => root.performance.now() : Date.now;
  const results = kernels.map(kernel => measure(kernel, now, samples, minMs));
  const line = 'JSBENCH ' + JSON.stringify({ clock, samples, minMs, results });
  if (clock !== 'guest TICKS' && typeof document === 'undefined' && typeof print === 'function') print(line);
  return line;
})(globalThis);
