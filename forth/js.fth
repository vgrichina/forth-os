\ js.fth: machine code words for JavaScript, and the stitcher. Loaded after boot.fth.

\ CODE keeps the text, with one space between its parts, up to a ; that stands alone. So a ;
\ inside must touch what is before it. It runs in the scope of vm/js.js, which has t = top of
\ stack, s = rest, r = return stack, at(a) put(a,n) push(n) pop(), D = all memory, run(xt).
: TEXT,    ( a u -- ) FOR COUNT C, NEXT DROP 20 C, ;
: CODE     ['] TEXT, MACHINE 0 C, REVEAL ;
\ Code just written must go from words, the instruction cache here   ( from to -- )
CODE SYNC  const to = pop(), from = pop();
  for (const [xt, w] of words) if (xt >= from && xt < to) w.f = lazy(xt, w) ;
CODE COMPILED  const xt = pop(); word(xt).f = make(xt) ;       \ now, so that its errors show now
: CODE     CODE LATEST @ 7FFFFFFF SYNC  LATEST @ 4 + @ COMPILED ;

\ A shorter way to write most words: a stack comment whose results are expressions, without
\ spaces, and what else is to do in { } before them. The stitcher can paste that:
\   CODE XOR a b -- a^b ;       CODE STORE n a -- { put(a,n) } ;
CODE NOTATION
  J.parse = text => {
    const m = /^((?:\w+ )*)-- ([^{]*)(?:{(.*)})? *$/.exec(text), list = x => x.split(' ').filter(x => x);
    return m && { args: list(m[1]), results: list(m[2]), body: m[3] || '' }; };
  make = xt => {
    if (at(xt) !== 5) return () => run(xt);                    /* REPLACE has been here */
    const text = source(xt), p = J.parse(text);
    if (!text) return J.stitch(at(xt - 4), xt);
    return js(p ? `()=>{${p.args.map(a => `let ${a}=pop();`).reverse().join('')}${p.body};${
      p.results.map(x => `push(${x});`).join('')}}` : `()=>{${text}}`); } ;
NOTATION

CODE XOR     a b -- a^b ;
CODE <       a b -- -(a<b) ;
CODE LSHIFT  a n -- a<<n ;
CODE RSHIFT  a n -- a>>>n ;
\ overflow or u=0 gives 0 -1
CODE UM/MOD  lo hi u -- rem quot {
  let rem = 0, quot = -1; lo >>>= 0; hi >>>= 0; u >>>= 0;
  if (!hi && u) { rem = lo % u; quot = lo / u; }
  else if (hi < u) { const n = BigInt(hi) << 32n | BigInt(lo), d = BigInt(u); rem = Number(n % d); quot = Number(n / d); } } ;
CODE SP@     push(s) ;
CODE SP!     s = t; t = at(s - 4) ;
CODE RP@     push(r) ;
CODE RP!     r = pop(); throw UNWIND ;

\ --- the stitcher ---
\ After NATIVE-ON a definition is compiled as always, to cells, and behind them comes
\   FEEDF00D | address of the cells | xt: NATIVE | 0, no text
\ The text is made from the cells when the word first runs. The code of each cell is pasted
\ after the other, with the stack in local variables: V has their names, the top last. What
\ is below them is in memory at S. Q is the same for the return stack. Where jumps meet, all
\ must have the same names: MEET moves them. Before a call all go to memory.
\ Forth's jumps nest, so a jump back is a continue of a loop, and one forward leaves a block
CODE STITCHER
  const ops = { 6: 'a -- a a', 7: 'a -- ', 8: 'a b -- b a', 9: 'a b -- a b a', 13: 'a b -- a+b', 14: 'a b -- a-b',
    15: 'a b -- Math.imul(a,b) high(a,b)', 16: 'a b -- a&b', 17: 'a b -- a|b', 18: 'a b -- -(a===b)',
    19: 'a b -- -(a>>>0<b>>>0)', 20: 'a -- D.getInt32(a,true)', 21: 'n a -- { D.setInt32(a,n,true) }', 22: 'a -- D.getUint8(a)',
    23: 'n a -- { D.setUint8(a,n) }' };
  const native = x => x > 63 && at(x) === 5, text = x => native(x) ? source(x) : '';
  const own = x => /\br\b/.test(text(x)) && !J.parse(text(x));   /* moves the return stack */
  J.go = x => native(x) ? word(x).f() : run(x);
  J.tick = () => { const x = M[BELL]; M[BELL] = 0; run(x); };

  /* the cells that can be reached, in order: x, its operand, or where it jumps to */
  const read = start => {
    const all = new Map(), todo = [];
    const go = a => { if (!all.has(a)) { all.set(a, { a }); todo.push(all.get(a)); } return all.get(a); };
    go(start);
    for (let n; n = todo.pop();) {
      const x = n.x = at(n.a), arg = at(n.a + 4);
      if (x === 2 || x === 3) n.to = go(arg);
      if (x === 1) n.arg = arg;
      if (x && x !== 2) go(n.a + (x === 1 || x === 3 ? 8 : 4)); }
    return [...all.values()].sort((m, n) => m.a - n.a); };
  /* with short words in place of their calls */
  const expand = (cells, outer) => {
    const list = read(cells);
    return list.flatMap((n, i) => {
      const body = n.x > 63 && short(n.x, outer);
      if (!body) return [n];
      n.x = -1;
      for (const m of body) if (!m.x) { m.x = 2; m.to = list[i + 1]; }
      return [n, ...body]; }); };
  const long = new Set();                       /* not short: so nobody looks again and again */
  const short = (x, outer) => {
    const cells = native(x) ? text(x) ? 0 : at(x - 4) : x;
    if (!cells || long.has(cells) || outer.includes(cells)) return;
    let body;
    try { body = expand(cells, [...outer, cells]); } catch (e) { return; }     /* a text among the cells */
    let deep = 0;
    const ok = body.length < 40 && body.every(n => {
      deep += (n.x === 10) - (n.x === 11);
      return deep >= (n.x === 12) && n.x !== cells && !own(n.x); });
    return ok ? body : void long.add(cells); };

  J.text = (cells, xt, links) => {
    const list = expand(cells, [cells]), labels = [], blocks = [], names = [];
    list.forEach((n, i) => n.i = i);
    for (const { to, x, i } of list) if (to && !(x === 2 && to.i === i + 1)) {
      const loop = to.i <= i, l = labels[to.i] = labels[to.i] || {}, b = loop ? l.loop : l.block;
      if (!b) blocks.push(l[loop ? 'loop' : 'block'] = { loop, from: loop ? to.i : i, to: loop ? i + 1 : to.i });
      else if (loop) b.to = i + 1; }
    for (let again = 1; again;) {                              /* make them nest */
      again = 0;
      for (const p of blocks) for (const q of blocks) if (p.from < q.from && q.from < p.to && p.to < q.to) {
        again = 1;
        if (!q.loop) q.from = p.from; else if (p.loop) p.to = q.to; else throw Error('jump into a loop'); } }
    blocks.sort((p, q) => p.from - q.from || q.to - p.to);

    let out = '', V = ['e0'], Q = [], alive = true;
    const name = () => { if (names.length > 3000) throw Error('too large');     /* a Worker in a page has 500 KB of stack for all */
      return names[names.push('e' + (names.length + 1)) - 1]; };
    const set = x => { const e = name(); out += `${e}=${x};`; return e; };
    const take = () => V.pop() || set('M[S>>2];S+=4');
    const spill = e => `M[(S-=4)>>2]=${e};`;
    const flush = () => { const e = take(); for (const v of V) out += spill(v); out += `t=${e};s=S;`; };
    const call = text => { flush(); out += text + ';S=s;'; V = [set('t')]; };
    const link = w => 'w' + (links.includes(w) ? links.indexOf(w) : links.push(w) - 1);
    const meet = i => {
      const l = labels[i];
      if (!l.V) { const some = (x, c) => x.map((_, k) => (names.push(c + i + '_' + k), c + i + '_' + k));
        l.V = some(V, 'v'); l.Q = some(Q, 'q'); }
      if (Q.length !== l.Q.length) throw Error('uneven return stack');
      const v = [...V];
      while (v.length > l.V.length) out += spill(v.shift());
      while (v.length < l.V.length) v.unshift(set('M[S>>2];S+=4'));
      const from = [...v, ...Q], to = [...l.V, ...l.Q], k = from.map((_, k) => k).filter(k => from[k] !== to[k]);
      if (k.length) out += `{const ${k.map(k => `m${k}=${from[k]}`)};${k.map(k => `${to[k]}=m${k}`).join(';')};}`; };

    for (let i = 0; i <= list.length; i++) {
      const l = labels[i];
      if (l && alive) meet(i);
      for (const b of blocks.filter(b => b.to === i).reverse()) {
        if (b.loop && alive) out += 'break;';
        out += '}\n';
        if (!b.loop) alive = true; }
      if (i === list.length) break;
      if (l) { V = [...l.V]; Q = [...l.Q]; alive = true; }
      for (const b of blocks.filter(b => b.from === i))
        out += b.loop ? `B${i}:for(;;){if(M[BELL]){s=S;J.tick();}\n` : `F${b.to}:{`;
      const { x, arg, to } = list[i], jump = () => { meet(to.i); out += to.i > i ? `break F${to.i};` : `continue B${to.i};`; };
      const p = J.parse(ops[x] || text(x));
      if (x === 0) { flush(); out += 'return;'; alive = false; }
      else if (x === 1) V.push(String(arg));
      else if (x === 2) { if (to.i !== i + 1) { jump(); alive = false; } }
      else if (x === 3) { const e = take(); out += `if(!${e}){`; jump(); out += '}'; }
      else if (x === 4) call('J.go(pop())');
      else if (x === 10) Q.push(take());
      else if (x === 11 || x === 12) {
        if (!Q.length) throw Error('return stack of the caller');
        V.push(x === 11 ? Q.pop() : Q[Q.length - 1]); }
      else if (p) {
        const from = p.args.map(take).reverse(), to = p.results.map(name);
        out += `{${p.args.map((a, k) => `let ${a}=${from[k]}|0;`).join('')}${p.body};${to.map((e, k) => `${e}=${p.results[k]}|0;`).join('')}}`;
        V.push(...to); }
      else if (own(x)) throw Error('return stack');
      else if (x > 0) call(x === cells ? link(word(xt)) + '.f()' : native(x) ? link(word(x)) + '.f()' : `run(${x})`);
    }
    return `(${links.map((_, k) => 'w' + k)})=>()=>{let S=s,e0=t${names.map(e => ',' + e).join('')};\n${out}}`; };
  /* what it cannot do stays as it is: J.why tells */
  J.stitch = (cells, xt) => {
    const links = [];
    try { return js(J.text(cells, xt, links))(...links); } catch (e) { J.why = e.message; return () => run(cells); } } ;
STITCHER

VARIABLE STITCH?  0 STITCH? !
: NATIVE-ON   1 STITCH? ! ;
: NATIVE-OFF  0 STITCH? ! ;
: STITCH   ( cells entry -- ) ALIGN FEEDF00D , SWAP ,  HERE SWAP 4 + !  5 , 0 , ;
: FAST     ( "name" -- ) \ a word that is there already; its old callers keep the old one
  PARSE-NAME FIND DUP 4 + @ DUP @ 5 = IF 2DROP EXIT THEN SWAP STITCH ;
: REPLACE  ( new old -- ) \ as in remote.fth: old does what new does, except where a short old was pasted
  SWAP OVER !  0 OVER 4 + !  DUP 4 + SYNC ;
: ;
  [COMPILE] ;  LATEST @ 7FFFFFFF SYNC
  STITCH? @ IF LATEST @ DUP 4 + @ SWAP STITCH THEN ; IMMEDIATE
