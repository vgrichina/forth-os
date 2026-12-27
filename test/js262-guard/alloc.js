const keep = [];

function make(seed) {
  const label = 'entry-' + seed;
  let next = seed;
  return function() {
    const point = { label, position: [next, next + 1] };
    next++;
    return point;
  };
}

let total = 0;
for (let batch = 0; batch < 12; batch++) {
  for (let slot = 0; slot < 160; slot++) {
    const id = batch * 160 + slot;
    const read = make(id);
    total += read().position[1];
    if (slot % 41 === 0) keep.push(read);
  }
  if (typeof gc === 'function') gc();
}
let lengths = 0;
for (const next of keep) {
  const value = next();
  if (value.label !== 'entry-' + (value.position[0] - 1)) throw Error('lost closure');
  lengths += value.label.length;
}
print(total + '|' + keep.length + '|' + lengths);
