\ mancode.fth: the machine code of mandel.fth, in JavaScript. PC and phone have their own.
\ ( pb -- ) a row of points: x y step count iterations to. 28 binary places.
\ The colour is 0 inside the set, else 16 + iterations mod 240
CODE DOTS  pb -- { let [x,y,step,count,all,to] = M.subarray(pb >> 2); const one = 2 ** -28;
  for (const q = y * one; count--; x = x + step | 0) {
    const p = x * one; let a = 0, b = 0, n = all;
    for (; n; n--) {
      const aa = a * a, bb = b * b;
      if (aa + bb > 4) break;
      b = 2 * a * b + q; a = aa - bb + p; }
    B[to++] = n ? 16 + (all - n) % 240 : 0; } } ;
