\ domjs.fth: the part of the DOM that is JavaScript itself: events, timers, forms, addresses .. See ../BROWSER.md, "Scripts".
\ dom.fth runs it once for each page with scripts, before theirs. $ has the words in Forth that it needs: the tree, the view, the
\ network. What it returns is a function that dom.fth calls for all that happens. No RegExp here: that would cost time at each start.
\ Names that begin with \x01 no script can list.
TEXT{ DOM-JS
(function ($) { "use strict";
const G = globalThis, O = Object, HTMLS = ["HTMLElement", "HTMLUnknownElement"];
// The page has only one execution agent. Integer accesses cannot race.
// Do not offer blocking waits or advertise worker support.
(function () {
  function index(a,i) {
    if(!(a instanceof Int8Array || a instanceof Uint8Array || a instanceof Int16Array ||
      a instanceof Uint16Array || a instanceof Int32Array || a instanceof Uint32Array))
      throw new TypeError("Expected an integer typed array");
    i=Math.trunc(+i)||0;
    if(i<0 || i>=a.length)throw new RangeError("Invalid atomic index");
    return i;
  }
  const integer=v=>Math.trunc(+v)||0;
  const modify=fn=>(a,i,v)=>{i=index(a,i);v=integer(v);const old=a[i];a[i]=fn(old,v);return old;};
  const api={
    load(a,i){return a[index(a,i)];},
    store(a,i,v){i=index(a,i);v=integer(v);a[i]=v;return v;},
    exchange:modify((x,v)=>v),
    add:modify((x,v)=>x+v), sub:modify((x,v)=>x-v),
    and:modify((x,v)=>x&v), or:modify((x,v)=>x|v), xor:modify((x,v)=>x^v),
    compareExchange(a,i,expected,replacement){
      i=index(a,i);
      const shift=32-a.BYTES_PER_ELEMENT*8, bits=integer(expected)<<shift;
      const match=a instanceof Int8Array || a instanceof Int16Array || a instanceof Int32Array ? bits>>shift : bits>>>shift;
      replacement=integer(replacement);
      const old=a[i];if(old===match)a[i]=replacement;return old;
    },
    notify(a,i){if(!(a instanceof Int32Array))throw new TypeError("Expected Int32Array");index(a,i);return 0;},
    isLockFree(n){return n===1 || n===2 || n===4;}
  };
  O.defineProperty(G,"Atomics",{value:api,writable:true,configurable:true});
})();

// WebAssembly binary loader. Keep bodies as ranges into a private byte copy.
// Only functions actually reached need a decoded control-flow graph.
(function () {
class CompileError extends Error {}
class LinkError extends Error {}
class RuntimeError extends Error {}
function check(ok) { if (!ok) throw new CompileError("Invalid or unsupported WebAssembly binary"); }
function trap(why) { throw new RuntimeError(why); }
const mods = new WeakMap();
function uint(x) { const n = Number(x); if (!(n >= 0 && n <= 65536 && Math.floor(n) === n)) throw new RangeError("Invalid memory size"); return n; }
class Memory {
  constructor(d) {
    const n = uint(d.initial), max = d.maximum === undefined ? 65536 : uint(d.maximum);
    if (n > max || d.shared && d.maximum === undefined) throw new RangeError("Invalid memory limits");
    this.maximum = max;
    this.shared = !!d.shared;
    this._buffer = d.shared ? G.__wasmBuffer(n) : new ArrayBuffer(n * 65536);
  }
  get buffer() { return this._buffer; }
  grow(delta) {
    const old = this.buffer.byteLength / 65536, n = old + uint(delta);
    if (n === old) return old;
    if (this.shared || n > this.maximum) throw new RangeError("Cannot grow memory");
    const next = new Uint8Array(n * 65536);
    next.set(new Uint8Array(this.buffer)); this._buffer = next.buffer; return old;
  }
}
class Table {
  constructor(d) { this.entries = new Array(uint(d.initial)).fill(null); this.maximum = d.maximum; }
  get length() { return this.entries.length; }
  get(i) { if ((i>>>0) >= this.length) throw new RangeError("Table index"); return this.entries[i]; }
  set(i,v) { this.get(i); this.entries[i] = v; }
}
class Global { constructor(d,v=0) { this.value = v; } valueOf() { return this.value; } }
class Reader {
  constructor(b,p=0,end=b.length) { this.b=b; this.p=p; this.end=end; }
  byte() { check(this.p < this.end); return this.b[this.p++]; }
  skip(n) { const p=this.p; check(n>=0 && p+n<=this.end); this.p+=n; return p; }
  take(n) { const p=this.skip(n); return this.b.subarray(p,p+n); }
  u() {
    let v=0;
    for(let i=0;i<35;i+=7) { const c=this.byte(); check(i!==28 || c<16); v|=(c&127)<<i; if(c<128)return v>>>0; }
    check(false);
  }
  i() {
    let v=0;
    for(let i=0;i<35;i+=7) { const c=this.byte(); check(i!==28 || c<8 || (c>=120 && c<128)); v|=(c&127)<<i;
      if(c<128)return c&64 && i<25 ? v|(-1<<(i+7)) : v; }
    check(false);
  }
  long() {
    let v=0n;
    for(let i=0;i<70;i+=7) { const c=this.byte(); v|=BigInt(c&127)<<BigInt(i);
      if(c<128)return BigInt.asIntN(64,c&64 ? v-(1n<<BigInt(i+7)) : v); }
    check(false);
  }
  float(n) { const p=this.skip(n), d=new DataView(this.b.buffer); return n===4?d.getFloat32(p,true):d.getFloat64(p,true); }
  str() { const a=this.take(this.u()); return $.utf8($.latin(a)); }
  limits() { const f=this.byte(), initial=this.u(), maximum=f&1?this.u():undefined; check(f<=3 && (!(f&1)||maximum>=initial)); return {initial,maximum,shared:!!(f&2)}; }
  init() {
    const op=this.byte();
    const v=op===65?this.i():op===66?this.long():op===67?this.float(4):op===68?this.float(8):op===35?{index:this.u()}:undefined;
    check(v!==undefined && this.byte()===11); return v;
  }
}
function parse(source) {
  const v=ArrayBuffer.isView(source)?new Uint8Array(source.buffer,source.byteOffset,source.byteLength):new Uint8Array(source);
  const b=new Uint8Array(v.length); b.set(v);
  const r=new Reader(b);
  for(const c of [0,97,115,109,1,0,0,0])check(c===r.byte());
  const m={b,types:[],imports:[],exports:[],custom:[],globals:[],globalTypes:[],globalFlags:[],funcs:[],data:[],elem:[],bodies:[],nf:0};
  let order=0;
  while(r.p<b.length) {
    const id=r.byte(), size=r.u(); r.end=r.p+size; check(r.end<=b.length);
    const rank=id===12?9.5:id;
    if(id) { check(rank>order); order=rank; }
    if(!id) { const name=r.str(); m.custom.push({name,bytes:r.take(r.end-r.p)}); }
    else if(id===8)m.start=r.u();
    else if(id===12)m.dataCount=r.u();
    else {
      const n=r.u(); check(n<=r.end-r.p);
      for(let j=0;j<n;j++) {
        if(id===1) {
          check(r.byte()===96);
          const args=r.take(r.u()), result=r.take(r.u());
          m.types.push({args,result});
        } else if(id===2) {
          const module=r.str(), name=r.str(), kind=r.byte();
          let desc;
          if(kind===0){desc=r.u(); m.funcs.push(desc); m.nf++;}
          else if(kind===1){check(r.byte()===112);desc=r.limits();}
          else if(kind===2)desc=r.limits();
          else if(kind===3){desc=r.take(2);m.globalTypes.push(desc[0]);m.globalFlags.push(desc[0]|(desc[1]?128:0));}
          else check(false);
          m.imports.push({module,name,kind,desc});
        } else if(id===3)m.funcs.push(r.u());
        else if(id===4){check(r.byte()===112);m.table=r.limits();}
        else if(id===5)m.memory=r.limits();
        else if(id===6){const t=r.byte();m.globalTypes.push(t);m.globalFlags.push(t|(r.byte()?128:0));m.globals.push(r.init());}
        else if(id===7)m.exports.push({name:r.str(),kind:r.byte(),index:r.u()});
        else if(id===9){
          check(r.u()===0); const at=r.init(), count=r.u(), list=[];
          for(let k=0;k<count;k++)list.push(r.u()); m.elem.push({at,list});
        } else if(id===10) {
          const size=r.u(), p=r.skip(size); check(size>=2 && b[p+size-1]===11); m.bodies.push(p,p+size);
        } else if(id===11){
          const flag=r.u(); check(flag<=2); if(flag===2)check(!r.u());
          const at=flag===1?null:r.init(); m.data.push({at,bytes:r.take(r.u())});
        } else check(false);
      }
    }
    check(r.p===r.end); r.end=b.length;
  }
  check(m.bodies.length===(m.funcs.length-m.nf)*2);
  for(let i=0;i<m.funcs.length;i++) check(m.funcs[i]<m.types.length);
  return m;
}
const kinds=["function","table","memory","global"];
class Module {
  constructor(src) { mods.set(this,parse(src)); }
  static customSections(m,name) { return mods.get(m).custom.filter(x=>x.name===name).map(x=>x.bytes.slice().buffer); }
  static imports(m) { return mods.get(m).imports.map(x=>({module:x.module,name:x.name,kind:kinds[x.kind]})); }
  static exports(m) { return mods.get(m).exports.map(x=>({name:x.name,kind:kinds[x.kind]})); }
}
function decode(m,index) {
  let onlyI32=true; const k=(index-m.nf)*2, r=new Reader(m.b,m.bodies[k],m.bodies[k+1]), locals=[], localTypes=[], ops=[], blocks=[];
  for(let j=r.u();j;j--) {
    const count=r.u(), type=r.byte(); if(type!==127)onlyI32=false; check(count<=65536-locals.length);
    for(let t=0;t<count;t++){localTypes.push(type);locals.push(type===126?0n:0);}
  }
  const begin=r.p;
  while(r.p<r.end) {
    let op=r.byte(), a,b;
    const inst={op}; ops.push(inst);
    if(op>=2 && op<=4) { a=r.i(); blocks.push(inst); }
    else if(op===5){ check(blocks.length && blocks[blocks.length-1].op===4); blocks[blocks.length-1].alt=ops.length; }
    else if(op===11){ if(blocks.length) blocks.pop().end=ops.length; else check(r.p===r.end); }
    else if(op===12 || op===13 || op===16 || op>=32 && op<=38 || op===63 || op===64)a=r.u();
    else if(op===14){a=[]; for(let n=r.u()+1;n;n--)a.push(r.u());}
    else if(op===17){a=r.u();b=r.u();}
    else if(op>=40 && op<=62){r.u();a=r.u();}
    else if(op===65)a=r.i();
    else if(op===66)a=r.long();
    else if(op===67 || op===68)a=r.float(op===67?4:8);
    else if(op===252 || op===253 || op===254){
      const sub=r.u(); inst.op=op*256+sub;
      if(op===252){if(sub>=8)a=r.u();if(sub===8||sub===10||sub===12||sub===14)b=r.u();}
      if(op===254){if(sub===3)r.byte();else {r.u();a=r.u();}}
      if(op===253){
        if(sub<=11 || sub>=84 && sub<=93){r.u();a=r.u();if(sub>=84&&sub<=91)b=r.byte();}
        else if(sub===12 || sub===13)a=r.take(16);
        else if(sub>=21&&sub<=34)a=r.byte();
      }
    } else check(op<=1 || op===15 || op===26 || op===27 || op>=69 && op<=196);
    inst.a=a; inst.b=b;
  }
  check(!blocks.length && ops.length && ops[ops.length-1].op===11);
  return {ops,locals,localTypes,onlyI32,begin,end:r.end};
}

const numeric = (() => {
  const signed = (value) => BigInt.asIntN(64, value);
  const unsigned = (value) => BigInt.asUintN(64, value);
  const round32 = (value) => Math.fround(value);
  const multiply32 = (a, b) => {
    const low = (a & 0xffff) * (b & 0xffff);
    const cross = (a >>> 16) * (b & 0xffff) + (a & 0xffff) * (b >>> 16);
    return (low + (cross << 16)) | 0;
  };
  const trap = (message) => { throw new Error(message); };
  const compare = (kind, a, b) => {
    switch (kind) {
      case 0: return a === b;
      case 1: return a !== b;
      case 2: return a < b;
      case 3: return a > b;
      case 4: return a <= b;
      case 5: return a >= b;
    }
  };
  const nearest = (x) => {
    if (!Number.isFinite(x) || x === 0) return x;
    const lower = Math.floor(x);
    const fraction = x - lower;
    const result = fraction === 0.5 ? lower + (lower % 2 !== 0 ? 1 : 0) : Math.round(x);
    return result === 0 && x < 0 ? -0 : result;
  };
  const floating = (kind, a, b) => {
    switch (kind) {
      case 0: return Math.abs(a);
      case 1: return -a;
      case 2: return Math.ceil(a);
      case 3: return Math.floor(a);
      case 4: return Math.trunc(a);
      case 5: return nearest(a);
      case 6: return Math.sqrt(a);
      case 7: return a + b;
      case 8: return a - b;
      case 9: return a * b;
      case 10: return a / b;
      case 11: return Math.min(a, b);
      case 12: return Math.max(a, b);
      case 13: return b < 0 || Object.is(b, -0) ? -Math.abs(a) : Math.abs(a);
    }
  };
  const trunc = (value, bits, isUnsigned, saturate) => {
    const limit = 2 ** (isUnsigned ? bits : bits - 1);
    const lower = isUnsigned ? 0 : -limit;
    const rounded = Math.trunc(value);
    if (Number.isNaN(value)) {
      if (!saturate) trap('invalid conversion to integer');
      return bits === 32 ? 0 : 0n;
    }
    if (rounded < lower || rounded >= limit) {
      if (!saturate) trap('integer overflow');
      if (bits === 32) return (rounded < lower ? lower : limit - 1) | 0;
      return signed(rounded < lower ? BigInt(lower) : BigInt(limit) - 1n);
    }
    return bits === 32 ? rounded | 0 : signed(BigInt(rounded));
  };
  const read64 = (d, at) => signed(BigInt(d.getUint32(at, true)) | BigInt(d.getUint32(at + 4, true)) << 32n);
  const write64 = (d, at, value) => {
    d.setUint32(at, Number(value & 0xffffffffn), true);
    d.setUint32(at + 4, Number(value >> 32n & 0xffffffffn), true);
  };
  const convert64ToF32 = (value) => {
    const magnitude = value < 0n ? -value : value;
    const shift = magnitude.toString(2).length - 24;
    if (shift <= 0) return Number(value);
    const n = BigInt(shift);
    const upper = magnitude >> n;
    const half = 1n << (n - 1n);
    const remainder = magnitude - (upper << n);
    const increment = remainder > half || (remainder === half && (upper & 1n) !== 0n);
    const rounded = (upper + (increment ? 1n : 0n)) << n;
    return Number(value < 0n ? -rounded : rounded);
  };
  return function numeric(op, s, imm) {
  const push = (value) => { s.push(value); return true; };
  if (op === 0x41 || op === 0x42 || op === 0x43 || op === 0x44) return push(imm);
  if (op === 0x45 || op === 0x50) return push(s.pop() === (op === 0x45 ? 0 : 0n) ? 1 : 0);
  if (op >= 0x46 && op <= 0x66) {
    let b = s.pop();
    let a = s.pop();
    const i32 = op < 0x50;
    let kind = op - (i32 ? 0x46 : op < 0x5b ? 0x51 : op < 0x61 ? 0x5b : 0x61);
    if (op < 0x5b && kind >= 2) {
      if ((kind & 1) === 1) {
        a = i32 ? a >>> 0 : unsigned(a);
        b = i32 ? b >>> 0 : unsigned(b);
      }
      kind = 2 + ((kind - 2) >> 1);
    }
    return push(compare(kind, a, b) ? 1 : 0);
  }
  if (op >= 0x67 && op <= 0x8a) {
    const big = op >= 0x79;
    const kind = op - (big ? 0x79 : 0x67);
    if (kind < 3) {
      let x = s.pop();
      if (!big) {
        if (kind === 0) return push(Math.clz32(x));
        if (kind === 1) return push(x === 0 ? 32 : 31 - Math.clz32(x & -x));
        let count = 0;
        while (x !== 0) { x &= x - 1; count++; }
        return push(count);
      }
      x = unsigned(x);
      if (kind === 0) return push(BigInt(x === 0n ? 64 : 64 - x.toString(2).length));
      if (kind === 1) return push(BigInt(x === 0n ? 64 : (x & -x).toString(2).length - 1));
      let count = 0;
      while (x !== 0n) { x &= x - 1n; count++; }
      return push(BigInt(count));
    }
    const b = s.pop();
    const a = s.pop();
    const zero = big ? 0n : 0;
    const shift = big ? b & 63n : b & 31;
    const ua = big ? unsigned(a) : a >>> 0;
    const ub = big ? unsigned(b) : b >>> 0;
    let result;
    if (kind >= 6 && kind <= 9) {
      if (b === zero) trap('integer divide by zero');
      if (kind === 6 && a === (big ? -0x8000000000000000n : -2147483648) && b === (big ? -1n : -1)) trap('integer overflow');
    }
    switch (kind) {
      case 3: result = a + b; break;
      case 4: result = a - b; break;
      case 5: result = big ? a * b : multiply32(a, b); break;
      case 6: result = a / b; break;
      case 7: result = ua / ub; break;
      case 8: result = a % b; break;
      case 9: result = ua % ub; break;
      case 10: result = a & b; break;
      case 11: result = a | b; break;
      case 12: result = a ^ b; break;
      case 13: result = a << shift; break;
      case 14: result = a >> shift; break;
      case 15: result = big ? ua >> shift : a >>> shift; break;
      case 16: result = big ? (ua << shift) | (ua >> (64n - shift)) : (a << shift) | (a >>> (32 - shift)); break;
      case 17: result = big ? (ua >> shift) | (ua << (64n - shift)) : (a >>> shift) | (a << (32 - shift)); break;
    }
    return push(big ? signed(result) : result | 0);
  }
  if (op >= 0x8b && op <= 0xa6) {
    const kind = op - (op <= 0x98 ? 0x8b : 0x99);
    const b = kind >= 7 ? s.pop() : undefined;
    const result = floating(kind, s.pop(), b);
    return push(op <= 0x98 ? round32(result) : result);
  }
  if (op >= 0xa7 && op <= 0xc4) {
    const x = s.pop();
    const reinterpret = () => new DataView(new ArrayBuffer(8));
    switch (op) {
      case 0xa7: return push(Number(BigInt.asIntN(32, x)));
      case 0xa8: case 0xaa: return push(trunc(x, 32, false, false));
      case 0xa9: case 0xab: return push(trunc(x, 32, true, false));
      case 0xac: return push(BigInt(x));
      case 0xad: return push(BigInt(x >>> 0));
      case 0xae: case 0xb0: return push(trunc(x, 64, false, false));
      case 0xaf: case 0xb1: return push(trunc(x, 64, true, false));
      case 0xb2: case 0xb6: return push(round32(x));
      case 0xb3: return push(round32(x >>> 0));
      case 0xb4: return push(convert64ToF32(x));
      case 0xb5: return push(convert64ToF32(unsigned(x)));
      case 0xb7: case 0xbb: return push(x);
      case 0xb8: return push(x >>> 0);
      case 0xb9: return push(Number(x));
      case 0xba: return push(Number(unsigned(x)));
      case 0xbc: { const d = reinterpret(); d.setFloat32(0, x, true); return push(d.getInt32(0, true)); }
      case 0xbd: { const d = reinterpret(); d.setFloat64(0, x, true); return push(read64(d, 0)); }
      case 0xbe: { const d = reinterpret(); d.setInt32(0, x, true); return push(d.getFloat32(0, true)); }
      case 0xbf: { const d = reinterpret(); write64(d, 0, x); return push(d.getFloat64(0, true)); }
      case 0xc0: return push(x << 24 >> 24);
      case 0xc1: return push(x << 16 >> 16);
      case 0xc2: return push(BigInt.asIntN(8, x));
      case 0xc3: return push(BigInt.asIntN(16, x));
      case 0xc4: return push(BigInt.asIntN(32, x));
    }
  }
  if (op >= 0xfc00 && op <= 0xfc07) return push(trunc(s.pop(), op < 0xfc04 ? 32 : 64, (op & 1) !== 0, true));
  if (op < 0xfd0c || op > 0xfdff || (op >= 0xfd54 && op <= 0xfd5d)) return false;
  const sub = op - 0xfd00;
  const view = (value) => new DataView(value.buffer, value.byteOffset, 16);
  const get = (d, kind, lane, u) => {
    switch (kind) {
      case 0: return u ? d.getUint8(lane) : d.getInt8(lane);
      case 1: return u ? d.getUint16(lane * 2, true) : d.getInt16(lane * 2, true);
      case 2: return u ? d.getUint32(lane * 4, true) : d.getInt32(lane * 4, true);
      case 3: { const n = read64(d, lane * 8); return u ? unsigned(n) : n; }
      case 4: return d.getFloat32(lane * 4, true);
      case 5: return d.getFloat64(lane * 8, true);
    }
  };
  const set = (d, kind, lane, x) => {
    switch (kind) {
      case 0: d.setInt8(lane, x); break;
      case 1: d.setInt16(lane * 2, x, true); break;
      case 2: d.setInt32(lane * 4, x, true); break;
      case 3: write64(d, lane * 8, x); break;
      case 4: d.setFloat32(lane * 4, x, true); break;
      case 5: d.setFloat64(lane * 8, x, true); break;
    }
  };
  const count = (kind) => kind === 4 ? 4 : kind === 5 ? 2 : 16 >> kind;
  const vector = (kind, fn) => {
    const result = new Uint8Array(16);
    const d = view(result);
    for (let lane = 0; lane < count(kind); lane++) set(d, kind, lane, fn(lane));
    return push(result);
  };
  const lanes = (kind, binary, u, fn) => {
    const b = binary ? view(s.pop()) : undefined;
    const a = view(s.pop());
    return vector(kind, (lane) => fn(get(a, kind, lane, u), binary ? get(b, kind, lane, u) : undefined));
  };
  if (sub === 0x0c) return push(new Uint8Array(imm));
  if (sub === 0x0d || sub === 0x0e) {
    const b = s.pop();
    const a = s.pop();
    return vector(0, (lane) => {
      const index = sub === 0x0d ? imm[lane] : b[lane];
      return index < 16 ? a[index] : sub === 0x0d ? b[index - 16] : 0;
    });
  }
  if (sub >= 0x0f && sub <= 0x14) {
    const x = s.pop();
    return vector(sub - 0x0f, () => x);
  }
  if (sub >= 0x15 && sub <= 0x22) {
    const kind = sub <= 0x17 ? 0 : sub <= 0x1a ? 1 : 2 + ((sub - 0x1b) >> 1);
    const replace = sub === 0x17 || sub === 0x1a || (sub >= 0x1b && (sub & 1) === 0);
    if (!replace) return push(get(view(s.pop()), kind, imm, sub === 0x16 || sub === 0x19));
    const x = s.pop();
    const result = new Uint8Array(s.pop());
    set(view(result), kind, imm, x);
    return push(result);
  }
  if ((sub >= 0x23 && sub <= 0x4c) || (sub >= 0xd6 && sub <= 0xdb)) {
    if (sub >= 0xd6) return lanes(3, true, false, (a, b) => compare(sub - 0xd6, a, b) ? -1n : 0n);
    const integer = sub < 0x41;
    const kind = integer ? Math.floor((sub - 0x23) / 10) : 4 + Math.floor((sub - 0x41) / 6);
    const raw = integer ? (sub - 0x23) % 10 : (sub - 0x41) % 6;
    const compareKind = integer && raw >= 2 ? 2 + ((raw - 2) >> 1) : raw;
    const u = integer && raw >= 2 && (raw & 1) !== 0;
    const b = view(s.pop());
    const a = view(s.pop());
    return vector(integer ? kind : kind === 4 ? 2 : 3, (lane) => {
      const yes = compare(compareKind, get(a, kind, lane, u), get(b, kind, lane, u));
      return kind === 5 ? (yes ? -1n : 0n) : (yes ? -1 : 0);
    });
  }
  if (sub === 0x53) {
    const a = s.pop();
    for (let i = 0; i < 16; i++) if (a[i] !== 0) return push(1);
    return push(0);
  }
  if (sub >= 0x4d && sub <= 0x52) {
    const mask = sub === 0x52 ? s.pop() : undefined;
    const b = sub !== 0x4d ? s.pop() : undefined;
    const a = s.pop();
    return vector(0, (i) => {
      switch (sub) {
        case 0x4d: return ~a[i];
        case 0x4e: return a[i] & b[i];
        case 0x4f: return a[i] & ~b[i];
        case 0x50: return a[i] | b[i];
        case 0x51: return a[i] ^ b[i];
        case 0x52: return a[i] & mask[i] | b[i] & ~mask[i];
      }
    });
  }
  if (sub === 0x5e || sub === 0x5f || (sub >= 0xf8 && sub <= 0xff)) {
    const a = view(s.pop());
    switch (sub) {
      case 0x5e: return vector(4, (i) => i < 2 ? get(a, 5, i, false) : 0);
      case 0x5f: return vector(5, (i) => get(a, 4, i, false));
      case 0xf8: case 0xf9: return vector(2, (i) => trunc(get(a, 4, i, false), 32, (sub & 1) !== 0, true));
      case 0xfa: case 0xfb: return vector(4, (i) => get(a, 2, i, (sub & 1) !== 0));
      case 0xfc: case 0xfd: return vector(2, (i) => i < 2 ? trunc(get(a, 5, i, false), 32, (sub & 1) !== 0, true) : 0);
      case 0xfe: case 0xff: return vector(5, (i) => get(a, 2, i, (sub & 1) !== 0));
    }
  }
  if ((sub >= 0x67 && sub <= 0x6a) || sub === 0x74 || sub === 0x75 || sub === 0x7a || sub === 0x94) {
    const f32 = sub >= 0x67 && sub <= 0x6a;
    const kind = f32 ? sub - 0x65 : sub === 0x74 ? 2 : sub === 0x75 ? 3 : sub === 0x7a ? 4 : 5;
    return lanes(f32 ? 4 : 5, false, false, (a) => floating(kind, a));
  }
  if (sub >= 0xe0 && sub <= 0xf7) {
    const f32 = sub < 0xec;
    const offset = sub - (f32 ? 0xe0 : 0xec);
    if (offset === 2) return false;
    const kind = offset < 2 ? offset : offset + 3;
    return lanes(f32 ? 4 : 5, offset >= 4, false, (a, b) => {
      if (offset === 10) return b < a ? b : a;
      if (offset === 11) return a < b ? b : a;
      return floating(kind, a, b);
    });
  }
  if (sub >= 0x7c && sub <= 0x7f) {
    const kind = sub < 0x7e ? 1 : 2;
    const u = (sub & 1) !== 0;
    const a = view(s.pop());
    return vector(kind, (i) => get(a, kind - 1, 2 * i, u) + get(a, kind - 1, 2 * i + 1, u));
  }
  const kind = (sub - 0x60) >> 5;
  const laneOp = sub & 31;
  const big = kind === 3;
  const zero = big ? 0n : 0;
  const clamp = (x, k, u) => {
    const max = 2 ** ((8 << k) - (u ? 0 : 1)) - 1;
    return Math.max(u ? 0 : -max - 1, Math.min(max, x));
  };
  if (laneOp === 3 || laneOp === 4) {
    const a = view(s.pop());
    let mask = 0;
    for (let i = 0; i < count(kind); i++) {
      const x = get(a, kind, i, false);
      if (laneOp === 3 && x === zero) return push(0);
      if (x < zero) mask |= 1 << i;
    }
    return push(laneOp === 3 ? 1 : mask);
  }
  if (laneOp === 5 || laneOp === 6) {
    if (kind >= 2) return false;
    const b = view(s.pop());
    const a = view(s.pop());
    const half = count(kind + 1);
    return vector(kind, (i) => clamp(get(i < half ? a : b, kind + 1, i % half, false), kind, laneOp === 6));
  }
  if (laneOp >= 7 && laneOp <= 10) {
    if (kind === 0) return false;
    const start = (laneOp & 1) === 0 ? count(kind) : 0;
    const u = laneOp >= 9;
    const a = view(s.pop());
    return vector(kind, (i) => {
      const x = get(a, kind - 1, start + i, u);
      return big ? BigInt(x) : x;
    });
  }
  if (laneOp >= 11 && laneOp <= 13) {
    const shift = s.pop() & ((8 << kind) - 1);
    return lanes(kind, false, laneOp === 13, (a) => {
      if (big) return laneOp === 11 ? a << BigInt(shift) : a >> BigInt(shift);
      if (laneOp === 11) return a << shift;
      return laneOp === 12 ? a >> shift : a >>> shift;
    });
  }
  if (laneOp >= 28) {
    if (kind === 0) return false;
    const b = view(s.pop());
    const a = view(s.pop());
    const start = (laneOp & 1) !== 0 ? count(kind) : 0;
    const u = laneOp >= 30;
    return vector(kind, (i) => {
      const x = get(a, kind - 1, start + i, u);
      const y = get(b, kind - 1, start + i, u);
      return big ? BigInt(x) * BigInt(y) : multiply32(x, y);
    });
  }
  if (sub === 0xba) {
    const b = view(s.pop());
    const a = view(s.pop());
    return vector(2, (i) => get(a, 1, 2 * i, false) * get(b, 1, 2 * i, false) +
        get(a, 1, 2 * i + 1, false) * get(b, 1, 2 * i + 1, false));
  }
  if (laneOp === 0 || laneOp === 1) return lanes(kind, false, false, (a) => laneOp === 1 || a < zero ? -a : a);
  if (sub === 0x62) {
    return lanes(0, false, true, (a) => {
      let n = 0;
      while (a !== 0) { a &= a - 1; n++; }
      return n;
    });
  }
  if (sub === 0x82) return lanes(1, true, false, (a, b) => clamp((a * b + 0x4000) >> 15, 1, false));
  if (laneOp === 14) return lanes(kind, true, false, (a, b) => a + b);
  if (laneOp === 17) return lanes(kind, true, false, (a, b) => a - b);
  if (laneOp === 21 && kind >= 1) return lanes(kind, true, false, (a, b) => big ? a * b : multiply32(a, b));
  if (laneOp === 15 || laneOp === 16 || laneOp === 18 || laneOp === 19) {
    if (kind >= 2) return false;
    const u = laneOp === 16 || laneOp === 19;
    return lanes(kind, true, u, (a, b) => clamp(laneOp < 17 ? a + b : a - b, kind, u));
  }
  if (laneOp >= 22 && laneOp <= 25 && !big) {
    return lanes(kind, true, (laneOp & 1) !== 0, (a, b) => laneOp < 24 ? Math.min(a, b) : Math.max(a, b));
  }
  if (laneOp === 27 && kind <= 1) return lanes(kind, true, true, (a, b) => (a + b + 1) >>> 1);
  return false;
}

})();
function address(i,n,len) { if(i<0 || i+n>len)trap("Memory access out of bounds"); return i; }
function memop(op,s,off,d) {
  const store=op>=54, v=store?s.pop():0, i=(s.pop()>>>0)+off;
  const width=[4,8,4,8,1,1,2,2,1,1,2,2,4,4,4,8,4,8,1,2,1,2,4][op-40];
  address(i,width,d.byteLength);
  if(store){
    if(op===56)d.setFloat32(i,v,true);
    else if(op===57)d.setFloat64(i,v,true);
    else if(width===8){d.setInt32(i,Number(BigInt.asIntN(32,v)),true);d.setInt32(i+4,Number(v>>32n),true);}
    else {
      const n=op>=60?Number(BigInt.asIntN(32,v)):v;
      if(width===1)d.setUint8(i,n);else if(width===2)d.setUint16(i,n,true);else d.setInt32(i,n,true);
    }
    return;
  }
  let x;
  if(op===42)x=d.getFloat32(i,true);
  else if(op===43)x=d.getFloat64(i,true);
  else if(op===41)x=BigInt(d.getUint32(i,true))|(BigInt(d.getInt32(i+4,true))<<32n);
  else {
    if(width===1)x=op&1?d.getUint8(i):d.getInt8(i);
    else if(width===2)x=op&1?d.getUint16(i,true):d.getInt16(i,true);
    else x=op===53?d.getUint32(i,true):d.getInt32(i,true);
    if(op>=48)x=BigInt(x);
  }
  s.push(x);
}
function atomic(op,s,off,d){
  if(op===3)return;
  if(op===0) {
    s.pop();
    const i=address((s.pop()>>>0)+off,4,d.byteLength);
    if(i%4)trap("Unaligned atomic");
    s.push(0); // No other agents can wait on a single-threaded memory.
    return;
  }
  if(op<16)trap("Atomic wait needs workers");
  const group=Math.floor((op-16)/7), kind=(op-16)%7;
  const width=[4,8,1,2,1,2,4][kind], big=kind===1||kind>=4;
  const y=group?s.pop():0, cmp=group===8?s.pop():0;
  const i=(s.pop()>>>0)+off;
  if(i%width)trap("Unaligned atomic");
  const tmp=[i];
  memop([40,41,45,47,49,51,53][kind],tmp,0,d);
  const x=tmp.pop();
  if(group!==1)s.push(x);
  if(group && (group!==8 || x===cmp)){
    let z=group===2?x+y:group===3?x-y:group===4?x&y:group===5?x|y:group===6?x^y:y;
    if(big)z=BigInt.asIntN(64,z);
    memop([54,55,58,59,60,61,62][kind],[i,z],0,d);
  }
}
function coerce(t,v) {
  if(t===127)return v|0;
  if(t===126)return BigInt.asIntN(64,v);
  return t===125?Math.fround(v):+v;
}
class Instance {
  constructor(module,imports={}) {
    const m=mods.get(module); if(!m)throw new TypeError("Expected a WebAssembly.Module");
    const exports=O.create(null), g=[], host=[], words=[], fun=[], data=m.data.map(x=>x.bytes);
    let memory, table, depth=0, d, u8;
    for(const item of m.imports) {
      const ns=imports[item.module], v=ns && ns[item.name];
      if(v===undefined)throw new LinkError("Missing import "+item.module+"."+item.name);
      if(item.kind===0){ if(typeof v!=="function")throw new LinkError(item.name); host.push(v); }
      else if(item.kind===1)table=v;
      else if(item.kind===2){
        const l=item.desc;
        if(!(v instanceof Memory) || v.buffer.byteLength<l.initial*65536 || v.shared!==l.shared ||
          l.maximum!==undefined && v.maximum>l.maximum) throw new LinkError("Incompatible memory");
        memory=v;
      } else g.push(v instanceof Global?v.value:v);
    }
    if(m.memory)memory=new Memory(m.memory);
    if(m.table)table=new Table(m.table);
    function refresh(){ d=new DataView(memory.buffer); u8=new Uint8Array(memory.buffer); }
    if(memory)refresh();
    const value=v=>typeof v==="object"?g[v.index]:v;
    for(const v of m.globals)g.push(value(v));
    for(let i=0;i<m.data.length;i++) {
      const seg=m.data[i];
      if(seg.at!==null){u8.set(seg.bytes,value(seg.at)>>>0);data[i]=null;}
    }
    for(const seg of m.elem)for(let j=0;j<seg.list.length;j++)table.set((value(seg.at)>>>0)+j,seg.list[j]);
    // Lower i32 control flow to pairs of cells for the Forth register machine.
    // Each call frame has 256 slots followed by the saved PC and destination.
    // Function indices map to entry offsets, never to machine addresses.
    const ints = t => t && t.result.length<=1 && (!t.result.length || t.result[0]===127) &&
      Array.from(t.args).every(x=>x===127);
    const flags=new Uint8Array(m.globalFlags), ig=new Int32Array(g.length);
    // A signature byte packs the i32 parameter count and one result bit.
    // 255 rejects mixed signatures before the compiler reads the body.
    if($.wasmCompile && !m.signatures) {
      m.signatures=new Uint8Array(m.types.map(t=>ints(t) && t.args.length<=64 ?
        t.args.length|(t.result.length<<7) : 255));
      m.funcs=new Uint32Array(m.funcs);
      m.bodies=new Uint32Array(m.bodies);
    }
    for(let j=0;j<g.length;j++)if(m.globalTypes[j]===127)ig[j]=g[j];
    let program, next=m.funcs.length, registers=[];
    function lower(word,sig) {
      const ops=word.ops, base=sig.args.length+word.locals.length, entry=next;
      if(!$.wasmThread || !memory || !word.onlyI32 || !ints(sig) || base>240 ||
        entry+2+ops.length*2>262144)return 0;
      if(!program){
        program=new Uint32Array(262144);
        program.fill(0xffffffff,0,m.nf); // imports always return to the host
      }
      let n=base, pc=entry+2, tables=pc+2*ops.length;
      const blocks=[{base,results:sig.result.length,exit:ops.length-1}];
      for(let j=0;j<ops.length;j++,pc+=2){
        const ins=ops[j], op=ins.op, a=ins.a;
        let code=op, dest=n, x=n-2, y=n-1, imm=a;
        const f=blocks[blocks.length-1];
        if(!f || n<base || n>255)return 0;
        if(op===1){program[pc]=1;continue;}
        if(op===0)n=f.base+f.results;
        else if(op>=2 && op<=4){
          if(a!==-64 && a!==-1)return 0;
          if(op===4){n--;imm=entry+2+2*(ins.alt===undefined?ins.end-1:ins.alt);}
          else {
            code=1;
            // A table of nested labels needs no per-label runtime work.
            // Keep the labels for branch resolution and jump over the run.
            if(op===2 && (!j || ops[j-1].op!==2) && ops[j+1]?.op===2){
              let end=j+2;
              while(end<ops.length && ops[end].op===2)end++;
              code=12;imm=entry+2+2*end;
            }
          }
          blocks.push({base:n,results:a===-1?1:0,exit:op===3?j+1:ins.end,loop:op===3});
        } else if(op===5 || op===11){
          if(n!==f.base+f.results)return 0;
          if(op===5){code=12;imm=entry+2+2*f.exit;n=f.base;}
          else {blocks.pop();code=blocks.length?1:15;}
        } else if(op===12 || op===13 || op===15){
          if(op===13)n--;
          const target=op===15?blocks[0]:blocks[blocks.length-1-a];
          if(!target)return 0;
          if(op===15 || target===blocks[0]){
            code=op===13?14:15;
            if(op===13)x=n-1;
          } else {
            if(!target.loop && target.results && n!==target.base+1)return 0;
            imm=entry+2+2*target.exit;
          }
          if(op!==13)n=f.base+f.results;
        } else if(op===14){
          if(a.length>256 || tables+a.length>program.length || n<=f.base)return 0;
          code=202;imm=tables;x=a.length-1;
          for(const level of a){
            const target=blocks[blocks.length-1-level];
            if(!target || target===blocks[0] || (!target.loop && target.results && n!==target.base+2))return 0;
            program[tables++]=entry+2+2*target.exit;
          }
          n=f.base+f.results;
        } else if(op===16){
          const t=m.types[m.funcs[a]]; if(!ints(t))return 0;
          if(words[a]?.native!==undefined)program[a]=0x80000000|words[a].native;
          n-=t.args.length;dest=n;x=t.args.length;n+=t.result.length;
        } else if(op===26){n--;code=1;}
        else if(op===27){dest=n-3;n-=2;}
        else if(op>=32 && op<=34){
          if(a>=base)return 0;
          if(op===32){x=a;n++;}else{dest=a;x=y;if(op===33)n--;}
          code=32;
        } else if(op===35 || op===36){
          if(m.globalTypes[a]!==127)return 0;
          n+=op===35?1:-1;
        } else if(op===40 || op>=44&&op<=47 || op===0xfe10){dest=y;x=y;code=op===0xfe10?200:op;}
        else if(op===54 || op===58 || op===59 || op===0xfe17){n-=2;code=op===0xfe17?201:op;}
        else if(op===0xfe1e || op===0xfe41 || op===0xfe48){
          code=op===0xfe1e?203:op===0xfe41?204:205;
          dest=op===0xfe48?n-3:n-2;n=dest+1;
        } else if(op===0xfc0a || op===0xfc0b){
          if(a!==0 || (op===0xfc0a && ins.b!==0))return 0;
          code=op===0xfc0a?206:207;n-=3;dest=n;
        } else if(op===65)n++;
        else if(op===69 || op>=103&&op<=105 || op===192 || op===193)dest=y;
        else if(op>=70&&op<=79 || op>=106&&op<=120){dest=x;n--;}
        else return 0;
        if(dest<0 || n<base || n>255)return 0;
        program[pc]=code|(dest<<8)|((x&255)<<16)|(y<<24);
        program[pc+1]=imm|0;
      }
      program[entry]=sig.args.length;program[entry+1]=word.locals.length;
      next=tables;return entry;
    }
    // A mixed-type interpreter often has an integer dispatch loop wrapped
    // around a few floating point or SIMD cases. Compile the integer cases
    // as one Forth word. Return the selected label to JS for any other case.
    function dispatch(word,sig,first,limit) {
      const ops=word.ops, count=limit-first, args=sig.args.length;
      if(!memory || !$.wasmThread || count<3 || count>256 || first===0)return null;
      let loop=first-1;
      while(loop>0 && ops[loop].op===1)loop--;
      if(ops[loop].op!==3 || ops[loop].a!==-64 || ops[limit].op===11)return null;
      let table=limit;
      while(table<limit+12 && ops[table] && ops[table].op!==14)table++;
      if(!ops[table] || ops[table].op!==14 || ops[table].a.some(n=>n>=count))return null;
      const slots=new Map(), body=[{op:3,a:-64}], labels=[];
      for(let j=0;j<count;j++){const label={op:2,a:-64};labels.push(label);body.push(label);}
      // Slot zero receives the return value. Only copy the i32 locals
      // actually referenced by this loop, preserving all other types.
      function emit(from,to,selector){
        let height=0;
        for(let j=from;j<to;j++){
          const ins=ops[j], op=ins.op, a=ins.a;
          if(op===1)continue;
          if(op>=32 && op<=34){
            if(selector && op!==32)return false;
            if((a<args?sig.args[a]:word.localTypes[a-args])!==127)return false;
            if(!slots.has(a))slots.set(a,slots.size+1);
            if(op!==32 && height<1)return false;
            height+=op===32?1:op===33?-1:0;
            body.push({op,a:slots.get(a)});continue;
          }
          if(op===65 || op===35 && m.globalTypes[a]===127)height++;
          else if(op===36 && m.globalTypes[a]===127 && !selector || op===26)height--;
          else if(op===40 || op>=44&&op<=47 || op===69 || op>=103&&op<=105 || op===192 || op===193){
            if(!height)return false;
          } else if(!selector && (op===54 || op===58 || op===59))height-=2;
          else if(op>=70&&op<=79 || op>=106&&op<=120){if(height<2)return false;height--;}
          else if(op===27){if(height<3)return false;height-=2;}
          else return false;
          if(height<0)return false;
          body.push(ins);
        }
        return height===(selector?1:0);
      }
      if(!emit(limit,table,true))return null;
      body.push(ops[table]);
      let compiled=0;
      for(let n=0;n<count;n++){
        const label=labels[count-1-n], start=ops[limit-1-n].end;
        const end=(n===count-1?ops[loop]:ops[limit-2-n]).end-1;
        body.push({op:11});label.end=body.length;
        const mark=body.length, last=ops[end-1];
        if(last && last.op===12 && last.a===count-n-1 && emit(start,end-1,false)){
          body.push(last);compiled++;
        } else {
          body.length=mark;body.push({op:65,a:n},{op:15});
        }
      }
      if(!compiled || slots.size>200)return null;
      body.push({op:11});body[0].end=body.length;
      body.push({op:0},{op:11});
      const entry=lower({onlyI32:true,ops:body,locals:new Array(slots.size+1)},{args:[],result:[127]});
      return entry?{entry,slots:Array.from(slots.keys())}:null;
    }
    function threaded(entry,args) {
      const r=registers[depth] || (registers[depth]=new Int32Array(258*193+2));
      r[0]=entry+2;r[1]=0;
      for(let j=0;j<args.length;j++)r[2+j]=args[j];
      r.fill(0,2+args.length,2+args.length+program[entry+1]);
      for(;;){
        const id=$.wasmThread(program,r,ig,u8,m.funcs,m.bodies,m.signatures,m.b,flags);
        if(id<0)return r[2];
        const t=m.types[m.funcs[id]], start=2+r[1]*258+(program[r[0]-2]>>>8&255);
        const input=[];
        for(let j=0;j<t.args.length;j++)input.push(r[start+j]);
        const result=call(id,input,true);
        if(t.result.length)r[start]=result;
      }
    }
    function imported(i,...args) { return call(i,args)|0; }
    function call(i,args,fromThread=false) {
      const sig=m.types[m.funcs[i]];
      if(!sig)trap("Invalid function");
      if(i<m.nf) {
        const result=host[i](...args);
        return sig.result.length?coerce(sig.result[0],result):undefined;
      }
      let word=words[i];
      if(!word) {
        const k=(i-m.nf)*2;
        word=words[i]={};
        const cached=program && program[i];
        if(cached>=0x80000000 && cached!==0xffffffff)word.native=cached&0x7fffffff;
        else if(!fromThread && $.wasmCompile && ints(sig) && m.bodies[k+1]-m.bodies[k]<=512) {
          if((!m.nf || !memory) && m.funcs.length<=256)
            word.native=$.wasmCompile(m.b,i,-1,flags);
          if(word.native===undefined)
            word.native=$.wasmCompile(m.b,i,-2,flags,m.funcs,m.bodies,m.signatures);
          if(program && word.native!==undefined)program[i]=0x80000000|word.native;
        }
      }
      if(word.native!==undefined && !fromThread) {
        const result=$.wasmFast(word.native,args,u8,imported,ig);
        if(result===null)trap("WebAssembly memory access out of bounds");
        if(result!==undefined)return sig.result.length?result:undefined;
      }
      // The Forth loop returns here for imports and unsupported bodies.
      if(word.entry===undefined) {
        const native=word.native;
        word=words[i]=decode(m,i);
        word.native=native;
        word.entry=lower(word,sig);
        if(program)program[i]=word.entry || 0xffffffff;
      }
      if(depth>192)trap("WebAssembly call stack exhausted");
      depth++;
      try {
        if(word.entry){
          const result=threaded(word.entry,args);
          return sig.result.length?result:undefined;
        }
        const s=[], l=args.concat(word.locals), ops=word.ops;
        const frames=[{base:0,end:ops.length,results:sig.result.length}];
        let pc=0;
        while(pc<ops.length){
          const ins=ops[pc++], op=ins.op, a=ins.a, b=ins.b;
          if(op===0)trap("unreachable");
          else if(op===1)continue;
          else if(op===2 && a===-64){
            // A switch can open hundreds of empty-signature blocks at once.
            // They all share one stack base. Keep their labels in the body.
            if(ins.until===undefined){
              let end=pc;
              while(end<ops.length && ops[end].op===2 && ops[end].a===-64)end++;
              ins.until=end;
            }
            const first=pc-1;
            if(ins.until-first>=3 && ins.dispatch===undefined)
              ins.dispatch=dispatch(word,sig,first,ins.until);
            if(ins.dispatch){
              const {entry,slots}=ins.dispatch;
              const r=registers[depth] || (registers[depth]=new Int32Array(258*193+2));
              r[0]=entry+2;r[1]=0;
              for(let j=0;j<slots.length;j++)r[3+j]=l[slots[j]];
              if($.wasmThread(program,r,ig,u8)!==-1)trap("Invalid dispatch return");
              for(let j=0;j<slots.length;j++)l[slots[j]]=r[3+j];
              const limit=ins.until-1-r[2];
              if(limit>first)frames.push({base:s.length,first,limit});
              pc=ops[limit].end;
            } else {
              frames.push({base:s.length,first,limit:ins.until});
              pc=ins.until;
            }
          } else if(op>=2 && op<=4){
            const take=op===4?s.pop():1, type=a>=0?m.types[a]:null;
            const frame={base:s.length-(type?type.args.length:0),start:pc,end:ins.end,loop:op===3,
              results:type?type.result.length:a===-64?0:1,params:type?type.args.length:0};
            frames.push(frame);
            if(!take)pc=ins.alt===undefined?ins.end-1:ins.alt;
          } else if(op===5 || op>=11 && op<=15) {
            if(op===13 && !s.pop())continue;
            let n=op===14?a[Math.min(s.pop()>>>0,a.length-1)]:op===12||op===13?a:0;
            let j=op===15?0:frames.length-1;
            while(j>=0 && n){
              const group=frames[j], count=group.limit===undefined?1:group.limit-group.first;
              if(n<count)break;
              n-=count;j--;
            }
            const f=frames[j]; if(!f)trap("Branch outside function");
            if(f.limit!==undefined){
              if(s.length<f.base)trap("Missing operand");
              f.limit-=n+1;
              pc=ops[f.limit].end;
              frames.length=f.limit===f.first?j:j+1;
              s.length=f.base;continue;
            }
            const loop=f.loop && op>=12, keep=loop?f.params:f.results;
            if(s.length<f.base+keep || f.base<0)trap("Missing result");
            for(let t=0;t<keep;t++)s[f.base+t]=s[s.length-keep+t];
            s.length=f.base+keep; frames.length=loop?j+1:j; pc=loop?f.start:f.end;
          } else if(op===16||op===17){
            const id=op===16?a:table.get(s.pop()>>>0);
            if(id===null || op===17 && m.funcs[id]!==a)trap("Indirect call type mismatch");
            const type=m.types[m.funcs[id]], count=type.args.length;
            if(s.length<count)trap("Missing argument");
            const result=call(id,s.splice(s.length-count,count));
            if(type.result.length)s.push(result);
          } else if(op===26)s.pop();
          else if(op===27){const cond=s.pop(), y=s.pop(), x=s.pop(); s.push(cond?x:y);}
          else if(op===32)s.push(l[a]);
          else if(op===33)l[a]=s.pop();
          else if(op===34)l[a]=s[s.length-1];
          else if(op===35)s.push(ig && m.globalTypes[a]===127?ig[a]:g[a]);
          else if(op===36){g[a]=s.pop();if(ig && m.globalTypes[a]===127)ig[a]=g[a];}
          else if(op>=40 && op<=62)memop(op,s,a,d);
          else if(op===63)s.push(d.byteLength/65536);
          else if(op===64){try{s.push(memory.grow(s.pop()>>>0));refresh();}catch(e){s.push(-1);}}
          else if(op>=65 && op<=68)s.push(a);
          else if(op===0xfc09)data[a]=null;
          else if(op===0xfc08 || op===0xfc0a || op===0xfc0b){
            const n=s.pop()>>>0, src=s.pop()>>>0, dest=address(s.pop()>>>0,n,u8.length);
            if(op===0xfc0b)$.wasmFill(u8.subarray(dest,dest+n),src&255);
            else {
              const from=op===0xfc08?data[a]:u8;
              address(src,n,from?from.length:0);
              if(n)$.wasmCopy(u8.subarray(dest,dest+n),from.subarray(src,src+n));
            }
          } else if(op>=0xfd07 && op<=0xfd0a){
            const n=1<<(op-0xfd07), i=address((s.pop()>>>0)+a,n,u8.length);
            const v=new Uint8Array(16);
            for(let j=0;j<16;j++)v[j]=u8[i+j%n];
            s.push(v);
          } else if(op>=0xfd54 && op<=0xfd5b){
            const n=1<<((op-0xfd54)%4), v=s.pop(), i=address((s.pop()>>>0)+a,n,u8.length);
            address(b*n,n,16);
            if(op>=0xfd58)u8.set(v.subarray(b*n,b*n+n),i);
            else {const out=v.slice();out.set(u8.subarray(i,i+n),b*n);s.push(out);}
          } else if(op===0xfd00 || op===0xfd0b){
            const v=op===0xfd0b?s.pop():null, i=address((s.pop()>>>0)+a,16,u8.length);
            if(v)u8.set(v,i);else s.push(u8.slice(i,i+16));
          } else if(op>=0xfe00 && op<=0xfe4e)atomic(op-0xfe00,s,a,d);
          else if(!numeric(op,s,a))trap("Unsupported Wasm instruction "+op.toString(16));
        }
        return sig.result.length?s.pop():undefined;
      } finally { depth--; }
    }
    function exported(i) {
      if(!fun[i])fun[i]=function(...args) {
        const sig=m.types[m.funcs[i]];
        const input=[]; for(let n=0;n<sig.args.length;n++)input.push(coerce(sig.args[n],args[n]));
        if(memory && d.buffer!==memory.buffer)refresh();
        return call(i,input);
      };
      return fun[i];
    }
    for(const item of m.exports) {
      const i=item.index;
      exports[item.name]=item.kind===0?exported(i):item.kind===1?table:item.kind===2?memory:new Global({},g[i]);
    }
    this.exports=exports;
    if(m.start!==undefined)call(m.start,[]);
  }
}
async function compile(bytes){ return new Module(bytes); }
async function instantiate(src,imports) {
  if(src instanceof Module)return new Instance(src,imports);
  const module=new Module(src);return {module,instance:new Instance(module,imports)};
}
function validate(bytes){
  try { const m=parse(bytes); for(let i=m.nf;i<m.funcs.length;i++)decode(m,i); return true; } catch(e){return false;}
}
O.defineProperty(G,"WebAssembly",{configurable:true,writable:true,value:{Module,Instance,Memory,Table,Global,CompileError,LinkError,RuntimeError,compile,instantiate,validate,
  async compileStreaming(src){return compile(await (await src).arrayBuffer());},
  async instantiateStreaming(src,imports){return instantiate(await (await src).arrayBuffer(),imports);}
}});
})();

// the classes of elements, each with its names if they are others than the class says
for (const s of ("Media Anchor=a Area Audio Video BR Base Body Button Canvas DList=dl Data DataList Details Dialog Div Embed FieldSet Font Form FrameSet HR Head Heading=h1,h2,h3,h4,h5,h6 Html IFrame Image=img Input LI Label Legend Link Map Menu Meta Meter Mod=del,ins OList=ol Object OptGroup " +
  "Option Output Paragraph=p Param Picture Pre=pre,listing,xmp Progress Quote=q,blockquote Script Select Slot Source Span Style Table TableCaption=caption TableCell=td,th TableCol=col,colgroup TableRow=tr TableSection=tbody,thead,tfoot Template TextArea Time Title Track UList=ul").split(" ")) {
  const [k, tags = k.toLowerCase()] = s.split("="), name = "HTML" + k + "Element", id = $.element(name, k === "Audio" || k === "Video" ? 13 : -1); HTMLS.push(name); if (k !== "Media") for (const t of tags.split(",")) $.tag(t, id); }
for (const t of "abbr,acronym,address,article,aside,b,basefont,bdi,bdo,big,center,cite,code,dd,dfn,dt,em,figcaption,figure,footer,header,hgroup,i,kbd,main,mark,nav,nobr,noembed,noframes,noscript,plaintext,rb,rp,rt,rtc,ruby,s,samp,search,section,small,strike,strong,sub,summary,sup,tt,u,var,wbr".split(",")) $.tag(t, 11);
const doc = $.doc();
const LIST = "\x01on", VAL = "\x01v", CHECK = "\x01c", KIDS = "\x01k", STYLE = "\x01s", DATA = "\x01d", RAN = "\x01r", CLASSES = "\x01l", CONTENT = "\x01t";
const set = (o, k, value) => O.defineProperty(o, k, { value, writable: true, configurable: true });
const get = (o, k, get, set) => O.defineProperty(o, k, { get, set, enumerable: true, configurable: true });
const gets = (o, from) => { for (const k of O.getOwnPropertyNames(from)) { const d = O.getOwnPropertyDescriptor(from, k); d.enumerable = "get" in d; O.defineProperty(o, k, d); } };
const all = o => { for (const k of O.keys(o)) { const v = o[k]; set(G, k, v); if (typeof v === "function" && v.prototype && k[0] < "a") named(v, k); } };
const named = (C, k) => { if (!O.hasOwn(C.prototype, Symbol.toStringTag)) O.defineProperty(C.prototype, Symbol.toStringTag, { value: k, configurable: true }); };
const low = s => String(s).toLowerCase();
const words = s => String(s).split("\n").join(" ").split("\t").join(" ").split("\r").join(" ").split("\f").join(" ").split(" ").filter(w => w);
const P = name => G[name].prototype;

// --- errors and the console ---
class DOMException extends Error {
  constructor(message = "", name = "Error") { super(message); set(this, "name", name); }
  get code() { return ["", "IndexSizeError", "", "HierarchyRequestError", "WrongDocumentError", "InvalidCharacterError", "", "NoModificationAllowedError", "NotFoundError", "NotSupportedError", "", "InvalidStateError",
    "SyntaxError", "", "", "InvalidAccessError", "", "", "SecurityError", "NetworkError", "AbortError", "", "QuotaExceededError", "TimeoutError", "", "DataCloneError"].indexOf(this.name) + 1 || 0; } }
{ const code = O.getOwnPropertyDescriptor(DOMException.prototype, "code").get; get(DOMException.prototype, "code", function () { const n = code.call(this); return n ? n - 1 : 0; }); }
const fail = (name, message) => { throw new DOMException(message, name); };
const show = (v, deep = 0) => {
  if (typeof v === "string") return deep ? JSON.stringify(v) : v;
  if (typeof v === "function") return "function " + v.name; if (typeof v !== "object" || v === null) return typeof v === "symbol" ? v.toString() : O.is(v, -0) ? "-0" : String(v);
  if (v instanceof Error) return v.stack || v.name + ": " + v.message;
  if (v instanceof Node) return v.nodeType === 1 ? "<" + v.localName + (v.id ? " id=" + v.id : "") + ">" : v.nodeName;
  if (deep > 2) return Array.isArray(v) ? "[..]" : "{..}";
  try { if (Array.isArray(v)) return "[" + v.slice(0, 50).map(x => show(x, deep + 1)).join(", ") + (v.length > 50 ? ", .." : "") + "]";
    const c = v.constructor && v.constructor !== O ? v.constructor.name + " " : "";
    return c + "{" + O.keys(v).slice(0, 30).map(k => k + ": " + show(v[k], deep + 1)).join(", ") + "}"; } catch (e) { return "[object]"; } };
const line = a => { a = [...a];
  if (typeof a[0] === "string" && a.length > 1 && a[0].includes("%")) {
    let s = "", f = a.shift(), i = 0;
    for (; i < f.length; i++) { const c = f[i + 1]; if (f[i] !== "%") s += f[i]; else if (c === "%") { s += "%"; i++; } else if (a.length && "sdifoOc".includes(c)) {
      const v = a.shift(); i++; if (c !== "c") s += c === "s" ? show(v) : c === "d" || c === "i" ? Math.trunc(v) : c === "f" ? Number(v) : show(v, 1); } else s += "%"; }
    a.unshift(s); }
  return a.map(v => show(v, typeof v === "string" ? 0 : 1)).join(" "); };
let deeper = ""; const counts = {}, times = {};
const say = n => (...a) => { $.log(n, deeper + line(a)); };
const console = { log: say(0), info: say(0), debug: say(0), dir: say(0), dirxml: say(0), table: say(0), warn: say(1), error: say(2), trace: say(0),
  assert(ok, ...a) { if (!ok) $.log(2, "Assertion failed" + (a.length ? ": " + line(a) : "")); },
  group(...a) { if (a.length) this.log(...a); deeper += "  "; }, groupCollapsed(...a) { console.group(...a); }, groupEnd() { deeper = deeper.slice(2); }, clear() {},
  count(n = "default") { counts[n] = (counts[n] || 0) + 1; $.log(0, n + ": " + counts[n]); }, countReset(n = "default") { counts[n] = 0; },
  time(n = "default") { times[n] = $.now(); }, timeLog(n = "default") { $.log(0, n + ": " + ($.now() - times[n]) + " ms"); }, timeEnd(n = "default") { console.timeLog(n); delete times[n]; } };
for (const k of O.keys(console)) console[k] = console[k].bind(console);
const first = e => e instanceof Error ? e.name + ": " + e.message : show(e);   // as Chrome logs what nobody caught: without the stack
let reporting = false;
const report = e => { // an error that nobody caught
  if (!reporting) { reporting = true;
    try { const ev = new KINDS.ErrorEvent("error", { cancelable: true, error: e, message: "Uncaught " + (e instanceof Error ? e.name + ": " + e.message : show(e)), filename: here }); if (!dispatch(G, ev)) return; }
    catch (x) { $.log(2, "Uncaught " + first(x)); } finally { reporting = false; } }
  $.log(2, "Uncaught " + first(e)); };

// --- events ---
const NONE = O.freeze([]);
class Event {
  constructor(type, o) {
    if (!arguments.length) throw new TypeError("Failed to construct 'Event': 1 argument required, but only 0 present.");
    this.type = String(type); this.target = this.currentTarget = null; this.eventPhase = 0; o = o || {};
    this.bubbles = !!o.bubbles; this.cancelable = !!o.cancelable; this.composed = !!o.composed; this.defaultPrevented = false; this.isTrusted = false; this.timeStamp = $.now();
    set(this, "\x01stop", 0); set(this, "\x01path", NONE); set(this, "\x01quiet", false); }
  preventDefault() { if (this.cancelable && !this["\x01quiet"]) this.defaultPrevented = true; }
  stopPropagation() { this["\x01stop"] |= 1; }
  stopImmediatePropagation() { this["\x01stop"] = 3; }
  composedPath() { return [...this["\x01path"]]; }
  initEvent(type, bubbles, cancelable) { this.type = String(type); this.bubbles = !!bubbles; this.cancelable = !!cancelable; }
  get srcElement() { return this.target; }
  get returnValue() { return !this.defaultPrevented; }  set returnValue(v) { if (!v) this.preventDefault(); }
  get cancelBubble() { return !!(this["\x01stop"] & 1); }  set cancelBubble(v) { if (v) this.stopPropagation(); } }
["CAPTURING_PHASE", "AT_TARGET", "BUBBLING_PHASE"].forEach((k, i) => { Event[k] = i + 1; set(Event.prototype, k, i + 1); });
all({ Event, DOMException, console });
const eventClass = (name, Base, fields) => all({ [name]: { [name]: class extends Base {
  constructor(type, o) { super(type, o); o = o || {}; for (const k in fields) this[k] = o[k] === undefined ? fields[k] : o[k]; } } }[name] });
eventClass("CustomEvent", Event, { detail: null }); eventClass("UIEvent", Event, { view: null, detail: 0 });
P("CustomEvent").initCustomEvent = function (t, b, c, detail) { this.initEvent(t, b, c); this.detail = detail; };
eventClass("MouseEvent", G.UIEvent, { screenX: 0, screenY: 0, clientX: 0, clientY: 0, button: 0, buttons: 0, relatedTarget: null, ctrlKey: false, shiftKey: false, altKey: false, metaKey: false, movementX: 0, movementY: 0 });
gets(P("MouseEvent"), { get x() { return this.clientX; }, get y() { return this.clientY; }, get pageX() { return this.clientX; }, get pageY() { return this.clientY + G.scrollY; }, get which() { return this.type === "mousemove" ? 0 : this.button + 1; },
  get offsetX() { return this.clientX - (this.target.getBoundingClientRect ? this.target.getBoundingClientRect().left : 0); }, get offsetY() { return this.clientY - (this.target.getBoundingClientRect ? this.target.getBoundingClientRect().top : 0); },
  getModifierState() { return false; } });
eventClass("PointerEvent", G.MouseEvent, { pointerId: 0, width: 1, height: 1, pressure: 0, tangentialPressure: 0, tiltX: 0, tiltY: 0, twist: 0, pointerType: "", isPrimary: false });
P("PointerEvent").getCoalescedEvents = function () { return [this]; };
eventClass("WheelEvent", G.MouseEvent, { deltaX: 0, deltaY: 0, deltaZ: 0, deltaMode: 0 });
eventClass("TouchEvent", G.UIEvent, { touches: NONE, targetTouches: NONE, changedTouches: NONE, ctrlKey: false, shiftKey: false, altKey: false, metaKey: false });
eventClass("KeyboardEvent", G.UIEvent, { key: "", code: "", location: 0, repeat: false, isComposing: false, ctrlKey: false, shiftKey: false, altKey: false, metaKey: false, keyCode: 0, charCode: 0, which: 0 });
P("KeyboardEvent").getModifierState = () => false;
eventClass("InputEvent", G.UIEvent, { data: null, inputType: "", isComposing: false }); eventClass("FocusEvent", G.UIEvent, { relatedTarget: null });
eventClass("ErrorEvent", Event, { message: "", filename: "", lineno: 0, colno: 0, error: undefined }); eventClass("PromiseRejectionEvent", Event, { promise: null, reason: undefined });
eventClass("MessageEvent", Event, { data: null, origin: "", lastEventId: "", source: null, ports: NONE }); eventClass("PopStateEvent", Event, { state: null });
eventClass("HashChangeEvent", Event, { oldURL: "", newURL: "" }); eventClass("ProgressEvent", Event, { lengthComputable: false, loaded: 0, total: 0 }); eventClass("SubmitEvent", Event, { submitter: null }); eventClass("FormDataEvent", Event, { formData: null });
eventClass("StorageEvent", Event, { key: null, oldValue: null, newValue: null, url: "", storageArea: null }); eventClass("PageTransitionEvent", Event, { persisted: false });
eventClass("TransitionEvent", Event, { propertyName: "", elapsedTime: 0, pseudoElement: "" }); eventClass("AnimationEvent", Event, { animationName: "", elapsedTime: 0, pseudoElement: "" });
eventClass("CloseEvent", Event, { wasClean: false, code: 0, reason: "" }); eventClass("MediaQueryListEvent", Event, { matches: false, media: "" });
class Touch { constructor(o) { O.assign(this, { identifier: 0, target: null, clientX: 0, clientY: 0, screenX: 0, screenY: 0, pageX: 0, pageY: 0, radiusX: 10, radiusY: 10, rotationAngle: 0, force: 1 }, o); } }

const TOUCHY = ["touchstart", "touchmove", "wheel", "mousewheel"];
const HEEDED = [...TOUCHY, "pointerdown", "pointermove"]; let rapt = 0;    // of so many listeners a finger has to ask whether the page may scroll
const removeListener = (me, type, l) => {
  if (l.gone) return;
  l.gone = true;
  if (!l.quiet && HEEDED.includes(type)) $.rapt(--rapt);
  me[LIST][type] = me[LIST][type].filter(x => x !== l);
  if (l.signal) l.signal.removeEventListener("abort", l.abort);
};
class EventTarget {
  addEventListener(type, f, o) {
    const me = this || G; if (f == null) return; type = String(type);
    if (typeof o !== "object" || o === null) o = { capture: !!o }; const capture = !!o.capture;
    if (o.signal && o.signal.aborted) return;
    let lists = me[LIST]; if (!lists) set(me, LIST, lists = O.create(null));
    const list = lists[type] || (lists[type] = []);
    if (list.some(l => l.f === f && l.capture === capture)) return;
    const top = me === G || me === doc || me === doc.body || me === doc.documentElement, quiet = o.passive === undefined ? top && TOUCHY.includes(type) : !!o.passive;
    const l = { f, capture, once: !!o.once, quiet, gone: false };
    list.push(l);
    if (!quiet && HEEDED.includes(type)) $.rapt(++rapt);
    if (o.signal) { l.signal = o.signal; l.abort = () => removeListener(me, type, l); l.signal.addEventListener("abort", l.abort, { once: true }); } }
  removeEventListener(type, f, o) {
    const list = (this || G)[LIST]?.[type], capture = !!(typeof o === "object" && o !== null ? o.capture : o); if (!list) return;
    const i = list.findIndex(l => l.f === f && l.capture === capture && !l.on);
    if (i >= 0) removeListener(this || G, type, list[i]); }
  dispatchEvent(ev) {
    if (!(ev instanceof Event)) throw new TypeError("Failed to execute 'dispatchEvent' on 'EventTarget': parameter 1 is not of type 'Event'.");
    if (ev.eventPhase) fail("InvalidStateError", "The event is already being dispatched.");
    ev.isTrusted = false; return dispatch(this || G, ev); } }
const HANDLERS = words("abort animationend animationstart beforeinput blur cancel canplay canplaythrough change click close contextmenu dblclick drag dragend dragover dragstart drop durationchange ended error focus focusin focusout input invalid keydown keypress keyup load loadstart loadeddata loadedmetadata mousedown mouseenter mouseleave mousemove mouseout mouseover mouseup pause play playing pointercancel pointerdown pointerenter pointerleave pointermove pointerout pointerover pointerup reset resize scroll seeked seeking select submit timeupdate toggle touchcancel touchend touchmove touchstart transitionend waiting wheel");
const compiled = new Map();
const handlerOf = (o, type) => { // onclick=".." in the page counts until a script sets the property
  const l = o[LIST]?.[type]?.find(l => l.on); if (l) return l.f;
  if (!(o instanceof Element) && o !== G) return null;
  const from = o === G ? doc.body : o; if (!from || o === doc.body && "\x01load\x01error\x01resize\x01scroll\x01hashchange\x01popstate\x01message\x01".includes("\x01" + type + "\x01")) return null;
  const s = $.attr(from, "on" + type); if (s === null) return null;
  let f = compiled.get(s); if (f === undefined) { try { f = $.eval("(function (event) {" + s + "\n})"); } catch (e) { report(e); f = null; } compiled.set(s, f); } return f; };
const on = (o, names, after) => { for (const n of names) get(o, "on" + n, function () { return handlerOf(this || G, n); }, function (f) {
  const me = this || G; if (typeof f !== "function") f = null; let lists = me[LIST]; if (!lists) set(me, LIST, lists = O.create(null));
  const list = lists[n] || (lists[n] = []), l = list.find(l => l.on); if (HEEDED.includes(n) && !!f !== !!l?.f) $.rapt(rapt += f ? 1 : -1);
  if (l) l.f = f; else list.push({ f, on: true, capture: false, once: false, quiet: false, gone: false }); if (after) after(me); }); };
let depth = 0;
const callOn = (o, ev, phase) => { // phase: 1 down, 2 both, 3 up
  const type = ev.type; let list = o[LIST]?.[type]; const attr = phase !== 1 && !list?.some(l => l.on) && handlerOf(o, type);
  if (attr) list = [{ f: attr, on: true }, ...list || NONE]; if (!list || !list.length) return;
  ev.currentTarget = o; ev.eventPhase = phase < 4 ? phase : 2;
  for (const l of [...list]) {                                           // those added now have to wait
    if (l.gone || !l.f || phase === 1 && !l.capture || phase === 3 && l.capture || phase === 2 && !l.capture || phase === 4 && l.capture) continue;
    if (l.once) removeListener(o, type, l);
    ev["\x01quiet"] = l.quiet;
    try { const f = l.f, r = typeof f === "function" ? type === "error" && l.on && ev instanceof G.ErrorEvent && o === G ? f.call(o, ev.message, ev.filename, ev.lineno, ev.colno, ev.error) : f.call(o, ev) : f.handleEvent(ev);
      if (l.on && (type === "error" && o === G ? r === true : r === false)) ev.preventDefault(); } catch (e) { report(e); }
    ev["\x01quiet"] = false; if (depth === 1) $.jobs();
    if (ev["\x01stop"] & 2) break; } };
let nowEvent; O.defineProperty(G, "event", { get: () => nowEvent, set(value) { O.defineProperty(G, "event", { value, writable: true }); }, enumerable: true, configurable: true });
const dispatch = (o, ev, target = o) => { // -> false if somebody said preventDefault
  const path = [o]; if (o instanceof Node) { for (let n = o.parentNode; n; n = n.parentNode) path.push(n); if (path[path.length - 1] === doc && ev.type !== "load") path.push(G); }
  const outer = nowEvent; nowEvent = ev; ev.target = target; ev["\x01path"] = path; const passed = () => ev["\x01stop"];
  for (let i = path.length - 1; i > 0 && !passed(); i--) callOn(path[i], ev, 1);
  if (!passed()) callOn(o, ev, 2); if (!passed()) callOn(o, ev, 4);
  if (ev.bubbles) for (let i = 1; i < path.length && !passed(); i++) callOn(path[i], ev, 3);
  ev.eventPhase = 0; ev.currentTarget = null; ev["\x01path"] = NONE; ev["\x01stop"] = 0; nowEvent = outer; return !ev.defaultPrevented; };
const KINDS = {}; // as they were before a script could change them
for (const k of ["Event", "CustomEvent", "UIEvent", "MouseEvent", "PointerEvent", "WheelEvent", "TouchEvent", "KeyboardEvent", "InputEvent", "FocusEvent", "ErrorEvent", "PromiseRejectionEvent", "MessageEvent", "PopStateEvent", "HashChangeEvent", "ProgressEvent", "SubmitEvent", "StorageEvent", "PageTransitionEvent", "MediaQueryListEvent"]) KINDS[k] = G[k];
const fire = (o, type, Kind = "Event", init, target) => { const ev = new KINDS[Kind](type, init); ev.isTrusted = true; return dispatch(o, ev, target); };
set(G, "\x01selectionchange", () => fire(doc, "selectionchange"));
O.setPrototypeOf(P("Node"), EventTarget.prototype);
class Window { constructor() { throw new TypeError("Illegal constructor"); } }
all({ EventTarget, Touch, Window });
for (const k of ["addEventListener", "removeEventListener", "dispatchEvent"]) set(G, k, EventTarget.prototype[k]);
const WINDOW = words("beforeunload hashchange message offline online pagehide pageshow popstate unload unhandledrejection rejectionhandled storage");
on(P("HTMLElement"), HANDLERS); on(P("SVGElement"), HANDLERS); on(G, HANDLERS.concat(WINDOW)); on(P("Document"), HANDLERS.concat(["readystatechange", "visibilitychange", "selectionchange"]));

// --- those who want to know what changes ---
const observers = [];
let told = false;
const tell = (target, type, more) => { // for MutationObserver
  for (const m of observers) for (const [node, o] of m["\x01see"]) {
    if (node !== target && !(o.subtree && node.contains(target)) || !(type === "childList" ? o.childList : type === "attributes" ? o.attributes && (!o.attributeFilter || o.attributeFilter.includes(more.attributeName)) : o.characterData)) continue;
    const r = O.assign({ type, target, addedNodes: NONE, removedNodes: NONE, previousSibling: null, nextSibling: null, attributeName: null, attributeNamespace: null, oldValue: null }, more);
    if (!(type === "attributes" ? o.attributeOldValue : o.characterDataOldValue)) r.oldValue = null;
    m["\x01list"].push(r); if (!told) { told = true; queueMicrotask(tellAll); } break; } };
const tellAll = () => { told = false; for (const m of [...observers]) { const list = m.takeRecords(); if (list.length) try { m["\x01f"].call(m, list, m); } catch (e) { report(e); } } };
class MutationObserver {
  constructor(f) { if (typeof f !== "function") throw new TypeError("MutationObserver needs a function"); set(this, "\x01f", f); set(this, "\x01see", new Map()); set(this, "\x01list", []); }
  observe(node, o = {}) { o = { ...o }; if (o.attributes === undefined && (o.attributeFilter || o.attributeOldValue)) o.attributes = true; if (o.characterData === undefined && o.characterDataOldValue) o.characterData = true;
    if (!o.childList && !o.attributes && !o.characterData) throw new TypeError("The options object must set at least one of 'attributes', 'characterData', or 'childList' to true.");
    this["\x01see"].set(node, o); if (!observers.includes(this)) observers.push(this); }
  disconnect() { this["\x01see"].clear(); this["\x01list"].length = 0; const i = observers.indexOf(this); if (i >= 0) observers.splice(i, 1); }
  takeRecords() { return this["\x01list"].splice(0); } }

// --- the tree ---
const element = (n = null, skip = "nextSibling") => { while (n && n.nodeType !== 1) n = n[skip]; return n; };
const kids = n => { const a = []; for (let c = n.firstChild; c; c = c.nextSibling) a.push(c); return a; };
class NodeList { item(i) { return this[i] || null; } }
class HTMLCollection { item(i) { return this[i] || null; } namedItem(n) { for (let i = 0; i < this.length; i++) if (this[i].id === n || this[i].getAttribute("name") === n) return this[i]; return null; } }
for (const k of ["forEach", "entries", "keys", "values", Symbol.iterator]) set(NodeList.prototype, k, Array.prototype[k]); set(HTMLCollection.prototype, Symbol.iterator, Array.prototype[Symbol.iterator]);
const fixed = a => O.setPrototypeOf(a, NodeList.prototype);              // as it was when asked for
const live = (make, Kind = HTMLCollection) => { // looks again if the tree has changed
  let a = make(), at = $.version(); const now = () => { if (at !== $.version()) { a = make(); at = $.version(); } return a; };
  if (!G.Proxy) return O.setPrototypeOf(a, Kind.prototype);
  return new Proxy(O.create(Kind.prototype), {
    get(o, k) { if (k === "length") return now().length; const c = typeof k === "string" ? k.charCodeAt(0) : 0; if (c > 47 && c < 58) return now()[k]; return k in o ? o[k] : typeof k === "string" && o instanceof HTMLCollection ? Kind.prototype.namedItem.call(now(), k) || undefined : undefined; },
    has(o, k) { return k in o || k in now(); }, ownKeys() { return O.keys(now()); }, getOwnPropertyDescriptor(o, k) { const v = now()[k]; return v === undefined ? undefined : { value: v, enumerable: true, configurable: true }; }, set() { return false; } }); };
// a template whose content was asked for has it in a fragment: for its HTML and for copies it gets that back for a moment
const opened = new Set(), whole = (n, make) => { if (!opened.size) return make(); const back = []; for (const t of opened) if ($.name(t) && n.contains(t)) { back.push(t); for (const c of kids(t[CONTENT])) $.put(c, t, null); } try { return make(); } finally { for (const t of back.reverse()) for (const c of kids(t)) $.put(c, t[CONTENT], null); } };
const html = (n, self) => whole(n, () => $.html(n, self));
const kept = (n, key, make) => { let v = n[key]; if (!v) set(n, key, v = make()); return v; };
const found = (root, sel, many) => { if ($.marks) $.marks(sel); const r = $.find(root, String(sel), many); if (r === undefined) fail("SyntaxError", "'" + sel + "' is not a valid selector."); return r; };
const isFragment = n => n.nodeType === 11;
const place = (parent, n, before, quiet) => {
  const was = n.parentNode, there = n.isConnected; if (before === n) before = n.nextSibling;
  if (observers.length && was && !quiet) tell(was, "childList", { removedNodes: [n], previousSibling: n.previousSibling, nextSibling: n.nextSibling });
  if (!$.put(n, parent, before)) { if (before && before.parentNode !== parent) fail("NotFoundError", "The node before which the new node is to be inserted is not a child of this node."); fail("HierarchyRequestError", "The new child element contains the parent."); }
  if (observers.length && !quiet) tell(parent, "childList", { addedNodes: [n], previousSibling: n.previousSibling, nextSibling: n.nextSibling });
  if (customs.size) { if (there) lost(n); came(n); } };
const put = (parent, n, before = null) => {
  if (!(n instanceof Node)) throw new TypeError("Failed to execute 'appendChild' on 'Node': parameter 1 is not of type 'Node'.");
  if (isFragment(n)) { const l = kids(n), prev = before ? before.previousSibling : parent.lastChild; for (const c of l) place(parent, c, before, true); if (observers.length && l.length) tell(parent, "childList", { addedNodes: l, previousSibling: prev, nextSibling: before }); } else place(parent, n, before);
  if (fresh.size && parent.isConnected) runFresh(); return n; };
const out = n => { const p = n.parentNode; if (!p) return; if (observers.length) tell(p, "childList", { removedNodes: [n], previousSibling: n.previousSibling, nextSibling: n.nextSibling });
  const there = customs.size && n.isConnected; if (focused && n.contains(focused)) focused = null; $.out(n); if (there) lost(n); };
const many = list => { if (list.length === 1 && list[0] instanceof Node) return list[0]; const f = $.fragment(); for (const n of list) put(f, n instanceof Node ? n : $.text(String(n))); return f; };
const fill = (n, s) => { // innerHTML = s
  const old = observers.length || customs.size ? kids(n) : NONE; if (focused && focused !== n && n.contains(focused)) focused = null;
  if (customs.size && n.isConnected) old.forEach(lost); $.setHtml(n, s); if (observers.length) tell(n, "childList", { removedNodes: old, addedNodes: kids(n) }); if (customs.size) kids(n).forEach(came); };
const copied = (n, deep) => { const c = whole(n, () => $.copy(n, deep)); if (n[VAL] !== undefined) set(c, VAL, n[VAL]); if (n[CHECK] !== undefined) set(c, CHECK, n[CHECK]); if (n[RAN]) set(c, RAN, true); else if (n.nodeType === 1 && n.localName === "script") fresh.add(c); if (customs.size) upgradeAll(c); return c; };
const textNode = s => $.text(String(s));
gets(P("Node"), { // parentNode firstChild lastChild nextSibling previousSibling nodeType contains are words of dom.fth
  get parentElement() { const p = this.parentNode; return p && p.nodeType === 1 ? p : null; }, get childNodes() { return kept(this, KIDS, () => live(() => kids(this), NodeList)); },
  get ownerDocument() { return this === doc ? null : doc; }, get isConnected() { return doc.contains(this); }, get baseURI() { return base(); },
  get nodeName() { const t = this.nodeType; return t === 1 ? this.tagName : t === 10 ? this.name : ["", "", "", "#text", "", "", "", "", "#comment", "#document", "", "#document-fragment"][t]; },
  get nodeValue() { return null; }, set nodeValue(v) {},
  get textContent() { return this === doc || this.nodeType === 10 ? null : $.all(this); },
  set textContent(s) { s = s === null ? "" : String(s); if (this === doc) return; const old = observers.length || customs.size ? kids(this) : NONE; if (customs.size) old.forEach(lost); if (focused && focused !== this && this.contains(focused)) focused = null;
    const only = this.firstChild; if (s && only && only.nodeType === 3 && !only.nextSibling && !observers.length && !this[KIDS]) { $.setData(only, s); return; }
    $.empty(this); if (s) $.put($.text(s), this, null); if (observers.length) tell(this, "childList", { removedNodes: old, addedNodes: kids(this) }); },
  hasChildNodes() { return !!this.firstChild; }, appendChild(n) { return put(this, n); }, insertBefore(n, before) { return put(this, n, before === undefined ? null : before); },
  removeChild(n) { if (!(n instanceof Node)) throw new TypeError("Failed to execute 'removeChild' on 'Node': parameter 1 is not of type 'Node'."); if (n.parentNode !== this) fail("NotFoundError", "Failed to execute 'removeChild' on 'Node': The node to be removed is not a child of this node."); out(n); return n; },
  replaceChild(n, old) { if (old.parentNode !== this) fail("NotFoundError", "The node to be replaced is not a child of this node."); if (n === old) return old; const next = old.nextSibling === n ? n.nextSibling : old.nextSibling; out(old); put(this, n, next); return old; },
  cloneNode(deep) { return copied(this, !!deep); }, getRootNode() { let n = this; while (n.parentNode) n = n.parentNode; return n; }, isSameNode(n) { return this === n; },
  isEqualNode(n) { return !!n && this.nodeType === n.nodeType && (this.nodeType === 1 ? this.outerHTML === n.outerHTML : this.nodeValue === n.nodeValue); },
  normalize() { for (const c of kids(this)) if (c.nodeType !== 3) c.normalize(); else if (!c.data) out(c); else { const p = c.previousSibling; if (p && p.nodeType === 3) { p.data += c.data; out(c); } } },
  compareDocumentPosition(n) { if (n === this) return 0; if (this.contains(n)) return 20; if (n.contains(this)) return 10; const up = x => { const a = []; for (; x; x = x.parentNode) a.unshift(x); return a; }, a = up(this), b = up(n); if (a[0] !== b[0]) return 37;
    let i = 0; while (a[i] === b[i]) i++; for (let x = a[i].nextSibling; x; x = x.nextSibling) if (x === b[i]) return 4; return 2; },
  lookupNamespaceURI() { return null; } });
O.entries({ ELEMENT_NODE: 1, ATTRIBUTE_NODE: 2, TEXT_NODE: 3, CDATA_SECTION_NODE: 4, COMMENT_NODE: 8, DOCUMENT_NODE: 9, DOCUMENT_TYPE_NODE: 10, DOCUMENT_FRAGMENT_NODE: 11,
  DOCUMENT_POSITION_DISCONNECTED: 1, DOCUMENT_POSITION_PRECEDING: 2, DOCUMENT_POSITION_FOLLOWING: 4, DOCUMENT_POSITION_CONTAINS: 8, DOCUMENT_POSITION_CONTAINED_BY: 16 }).forEach(([k, v]) => { set(Node, k, v); set(Node.prototype, k, v); });
const childNode = { remove() { out(this); }, before(...l) { if (this.parentNode) put(this.parentNode, many(l), this); }, after(...l) { const p = this.parentNode; if (p) { let next = this.nextSibling; while (next && l.includes(next)) next = next.nextSibling; put(p, many(l), next); } },
  replaceWith(...l) { const p = this.parentNode; if (p) { let next = this.nextSibling; while (next && l.includes(next)) next = next.nextSibling; if (!l.includes(this)) out(this); put(p, many(l), next); } } };
const parentNode = { get children() { return kept(this, KIDS + "e", () => live(() => kids(this).filter(n => n.nodeType === 1))); },
  get firstElementChild() { return element(this.firstChild); }, get lastElementChild() { return element(this.lastChild, "previousSibling"); }, get childElementCount() { return this.children.length; },
  append(...l) { if (l.length) put(this, many(l)); }, prepend(...l) { if (l.length) put(this, many(l), this.firstChild); }, replaceChildren(...l) { const n = l.length ? many(l) : null; for (const c of kids(this)) if (c !== n) out(c); if (n) put(this, n); },
  querySelector(s) { return found(this, s, false); }, querySelectorAll(s) { return fixed(found(this, s, true)); } };
const siblings = { get nextElementSibling() { return element(this.nextSibling); }, get previousElementSibling() { return element(this.previousSibling, "previousSibling"); } };
const byTag = { getElementsByTagName(s) { s = String(s); return live(() => found(this, s === "*" ? s : CSS.escape(s), true)); }, getElementsByClassName(s) { const c = words(s); return live(() => c.length ? found(this, c.map(w => "." + CSS.escape(w)).join(""), true) : []); },
  getElementsByTagNameNS(ns, s) { return this.getElementsByTagName(s); } };
gets(P("CharacterData"), childNode); gets(P("CharacterData"), siblings);
gets(P("CharacterData"), { get data() { return $.data(this); }, set data(s) { const old = observers.length ? $.data(this) : null; $.setData(this, s === null ? "" : String(s)); if (observers.length) tell(this, "characterData", { oldValue: old }); },
  get nodeValue() { return $.data(this); }, set nodeValue(s) { this.data = s; }, get textContent() { return $.data(this); }, set textContent(s) { this.data = s; }, get length() { return $.data(this).length; }, get wholeText() { return $.data(this); },
  appendData(s) { this.data += s; }, substringData(i, n) { return this.data.substr(i, n); }, insertData(i, s) { this.replaceData(i, 0, s); }, deleteData(i, n) { this.replaceData(i, n, ""); }, replaceData(i, n, s) { const d = this.data; this.data = d.slice(0, i) + s + d.slice(i + n); },
  splitText(i) { const t = $.text(this.data.slice(i)); this.data = this.data.slice(0, i); if (this.parentNode) put(this.parentNode, t, this.nextSibling); return t; } });
gets(P("DocumentType"), childNode); gets(P("DocumentType"), { get name() { return "html"; }, get publicId() { return ""; }, get systemId() { return ""; } });
gets(P("DocumentFragment"), parentNode); gets(P("DocumentFragment"), { getElementById(id) { return found(this, "#" + CSS.escape(id), false); } });

// --- attributes, classes, style ---
const setAttr = (n, name, v) => { name = low(name); v = String(v); const old = observers.length || customs.size ? $.attr(n, name) : null;
  if (!$.setAttr(n, name, v)) fail("InvalidCharacterError", "'" + name + "' is not a valid attribute name."); if (observers.length) tell(n, "attributes", { attributeName: name, oldValue: old }); if (customs.size) attrChanged(n, name, old, v); loadAttr(n, name); };
const noAttr = (n, name) => { name = low(name); const old = $.attr(n, name); if (old === null) return; $.noAttr(n, name); if (observers.length) tell(n, "attributes", { attributeName: name, oldValue: old }); if (customs.size) attrChanged(n, name, old, null); if ($.mediaLoad && n instanceof G.HTMLMediaElement) loadAttr(n, name); };
class Attr { constructor(owner, name, value) { this.ownerElement = owner; this.name = this.localName = this.nodeName = name; set(this, VAL, value); } get value() { return this.ownerElement ? $.attr(this.ownerElement, this.name) : this[VAL]; } set value(v) { if (this.ownerElement) setAttr(this.ownerElement, this.name, v); else this[VAL] = String(v); }
  get nodeValue() { return this.value; } get specified() { return true; } get nodeType() { return 2; } }
class DOMTokenList {
  constructor(n, name) { set(this, "\x01n", n); set(this, "\x01a", name); }
  get value() { return $.attr(this["\x01n"], this["\x01a"]) || ""; }  set value(v) { setAttr(this["\x01n"], this["\x01a"], v); }
  get length() { return words(this.value).length; }
  item(i) { return words(this.value)[i] || null; }  contains(c) { return words(this.value).includes(String(c)); }
  add(...cs) { const l = [...new Set(words(this.value))]; for (const c of cs) { check(c); if (!l.includes(String(c))) l.push(String(c)); } this.value = l.join(" "); }
  remove(...cs) { cs.forEach(check); cs = cs.map(String); if (this.value || $.attr(this["\x01n"], this["\x01a"]) !== null) this.value = [...new Set(words(this.value))].filter(c => !cs.includes(c)).join(" "); }
  toggle(c, force) { check(c); const has = this.contains(c); if (has ? force === undefined || !force : force === undefined || force) { has ? this.remove(c) : this.add(c); return !has; } return has; }
  replace(a, b) { const l = words(this.value), i = l.indexOf(String(a)); if (i < 0) return false; l[i] = String(b); this.value = [...new Set(l)].join(" "); return true; }
  forEach(f, me) { words(this.value).forEach((c, i) => f.call(me, c, i, this)); }  toString() { return this.value; }  supports() { return true; }
  [Symbol.iterator]() { return words(this.value)[Symbol.iterator](); } }
const check = c => { c = String(c); if (!c) fail("SyntaxError", "The token provided must not be empty."); if (words(c)[0] !== c) fail("InvalidCharacterError", "The token provided ('" + c + "') contains HTML space characters, which are not valid in tokens."); };
const PROPS = words(`align-content align-items align-self animation animation-delay animation-duration animation-name appearance aspect-ratio backdrop-filter backface-visibility background background-attachment background-clip background-color
 background-image background-position background-repeat background-size border border-bottom border-bottom-color border-bottom-left-radius border-bottom-right-radius border-bottom-style border-bottom-width border-collapse border-color border-left
 border-left-color border-left-style border-left-width border-radius border-right border-right-color border-right-style border-right-width border-spacing border-style border-top border-top-color border-top-left-radius border-top-right-radius
 border-top-style border-top-width border-width bottom box-shadow box-sizing clear clip clip-path color column-count column-gap columns contain content cursor direction display fill fill-opacity filter flex flex-basis flex-direction flex-flow
 flex-grow flex-shrink flex-wrap float font font-family font-size font-style font-variant font-weight gap grid grid-area grid-auto-flow grid-column grid-gap grid-row grid-template-areas grid-template-columns grid-template-rows height hyphens inset isolation
 justify-content justify-items justify-self left letter-spacing line-height list-style list-style-type margin margin-bottom margin-left margin-right margin-top mask max-height max-width min-height min-width mix-blend-mode object-fit object-position opacity order
 outline outline-color outline-offset outline-style outline-width overflow overflow-wrap overflow-x overflow-y padding padding-bottom padding-left padding-right padding-top perspective place-content place-items pointer-events position resize right rotate row-gap
 scale scroll-behavior stroke stroke-dasharray stroke-dashoffset stroke-width tab-size table-layout text-align text-decoration text-indent text-overflow text-shadow text-transform top touch-action transform transform-origin transform-style transition
 transition-delay transition-duration transition-property transition-timing-function translate user-select vertical-align visibility white-space width will-change word-break word-spacing word-wrap writing-mode z-index zoom`);
const camel = s => { let r = ""; for (let i = 0; i < s.length; i++) r += s[i] === "-" ? (s[++i] || "").toUpperCase() : s[i]; return r; };
const dashed = s => { let r = ""; for (const c of s) r += c >= "A" && c <= "Z" ? "-" + c.toLowerCase() : c; return r; };
class CSSStyleDeclaration { // of style="..", or, if it is only to be read, what counts
  getPropertyValue(p) { const n = this["\x01n"]; if (!n) return ""; p = String(p).startsWith("--") ? String(p) : low(p); return (this["\x01all"] ? $.seen(n, p) : $.sty(n, p)) || ""; }
  setProperty(p, v, important) { const n = this["\x01n"]; if (this["\x01all"]) fail("NoModificationAllowedError", "These styles are computed, and therefore the '" + p + "' property is read-only."); p = String(p).startsWith("--") ? String(p) : low(p);
    const old = observers.length ? $.attr(n, "style") : null; $.setSty(n, p, v === null || v === undefined ? "" : String(v).trim() + (important ? " !important" : "")); if (observers.length) tell(n, "attributes", { attributeName: "style", oldValue: old }); }
  removeProperty(p) { const old = this.getPropertyValue(p); if (old) this.setProperty(p, ""); return old; }  getPropertyPriority() { return ""; }
  get cssText() { return this["\x01all"] ? "" : $.attr(this["\x01n"], "style") || ""; }  set cssText(s) { setAttr(this["\x01n"], "style", s); }
  get names() { return this["\x01all"] ? PROPS : this.cssText.split(";").map(s => s.split(":")[0].trim()).filter(s => s); } get length() { return this.names.length; }  item(i) { return this.names[i] || ""; }
  get cssFloat() { return this.getPropertyValue("float"); } set cssFloat(v) { this.setProperty("float", v); } }
let styled = false;
const styleOf = (n, seen) => {
  if (!styled) { styled = true; for (const p of PROPS) { const d = { get() { return this.getPropertyValue(p); }, set(v) { this.setProperty(p, v); }, enumerable: true, configurable: true }, c = camel(p);
    O.defineProperty(CSSStyleDeclaration.prototype, c, d); if (c !== p) O.defineProperty(CSSStyleDeclaration.prototype, p, { ...d, enumerable: false }); if (p === "transform" || p === "transition" || p === "animation" || p === "appearance") O.defineProperty(CSSStyleDeclaration.prototype, camel("-webkit-" + p), d); } }
  const s = O.create(CSSStyleDeclaration.prototype); set(s, "\x01n", n); set(s, "\x01all", seen); return s; };
const dataOf = n => { const key = k => "data-" + dashed(String(k)), names = () => n.getAttributeNames().filter(a => a.startsWith("data-")).map(a => camel(a.slice(5)));
  if (!G.Proxy) { const o = {}; for (const k of names()) o[k] = $.attr(n, key(k)); return o; }
  return new Proxy({}, { get(o, k) { if (typeof k === "symbol") return o[k]; const v = $.attr(n, key(k)); return v === null ? o[k] : v; }, set(o, k, v) { setAttr(n, key(k), v); return true; }, has(o, k) { return typeof k === "string" && $.attr(n, key(k)) !== null; },
    deleteProperty(o, k) { noAttr(n, key(k)); return true; }, ownKeys: names, getOwnPropertyDescriptor(o, k) { const v = typeof k === "string" ? $.attr(n, key(k)) : null; return v === null ? undefined : { value: v, writable: true, enumerable: true, configurable: true }; } }); };
class DOMRect { constructor(x = 0, y = 0, width = 0, height = 0) { this.x = x; this.y = y; this.width = width; this.height = height; }
  get left() { return Math.min(this.x, this.x + this.width); } get right() { return Math.max(this.x, this.x + this.width); } get top() { return Math.min(this.y, this.y + this.height); } get bottom() { return Math.max(this.y, this.y + this.height); }
  toJSON() { const { x, y, width, height, top, right, bottom, left } = this; return { x, y, width, height, top, right, bottom, left }; } }
const scrollSize = (n, axis) => {
  const client = axis ? n.clientHeight : n.clientWidth, end = $.extent(n);
  if (!end) return client;
  return Math.max(client, Math.round(end[axis] - boxOf(n)[axis] - (axis ? n.clientTop : n.clientLeft)));
};
const boxOf = n => $.box(n) || [0, 0, 0, 0];
const SVG = "http://www.w3.org/2000/svg", HTML = "http://www.w3.org/1999/xhtml", isBody = n => n === doc.body || n === doc.documentElement;
const inside = (n, s) => { const t = $.make(n.nodeType === 1 && n.localName !== "html" ? n.localName : "body", 0); $.setHtml(t, String(s)); const f = $.fragment(); for (const c of kids(t)) $.put(c, f, null); return f; }; // s as nodes, as if they stood in n
gets(P("Element"), childNode); gets(P("Element"), parentNode); gets(P("Element"), siblings); gets(P("Element"), byTag);
gets(P("Element"), {
  get localName() { return $.name(this); }, get tagName() { const s = $.name(this); return $.space(this) ? s : s.toUpperCase(); }, get namespaceURI() { const s = $.space(this); return s === 8 ? SVG : s ? "http://www.w3.org/1998/Math/MathML" : HTML; }, get prefix() { return null; },
  get id() { return $.attr(this, "id") || ""; }, set id(v) { setAttr(this, "id", v); }, get className() { return $.attr(this, "class") || ""; }, set className(v) { setAttr(this, "class", v); },
  get classList() { return kept(this, CLASSES, () => new DOMTokenList(this, "class")); }, set classList(v) { setAttr(this, "class", v); }, get slot() { return ""; }, get shadowRoot() { return null; },
  get innerHTML() { return html(this[CONTENT] || this, false); }, set innerHTML(s) { fill(this[CONTENT] || this, s === null ? "" : String(s)); }, get outerHTML() { return html(this, true); },
  set outerHTML(s) { const p = this.parentNode; if (p) { const n = inside(p, s), next = this.nextSibling; out(this); put(p, n, next); } },
  insertAdjacentHTML(where, s) { this.insertAdjacentElement(where, inside(low(where).startsWith("be") && low(where) !== "beforeend" || low(where) === "afterend" ? this.parentNode || this : this, s)); },
  insertAdjacentText(where, s) { this.insertAdjacentElement(where, textNode(s)); },
  insertAdjacentElement(where, n) { where = low(where); const p = this.parentNode; if (where === "beforebegin") { if (p) put(p, n, this); } else if (where === "afterbegin") put(this, n, this.firstChild); else if (where === "beforeend") put(this, n); else if (where === "afterend") { if (p) put(p, n, this.nextSibling); } else fail("SyntaxError", "The value provided ('" + where + "') is not one of 'beforebegin', 'afterbegin', 'beforeend', or 'afterend'."); return n; },
  getAttribute(k) { return $.attr(this, low(k)); }, setAttribute(k, v) { setAttr(this, k, v); }, hasAttribute(k) { return $.attr(this, low(k)) !== null; }, removeAttribute(k) { noAttr(this, k); },
  toggleAttribute(k, force) { const has = this.hasAttribute(k); if (has) { if (force) return true; noAttr(this, k); return false; } if (force === false) return false; setAttr(this, k, ""); return true; },
  getAttributeNames() { const a = []; for (let i = 0, k; (k = $.attrAt(this, i)) !== null; i++) a.push(k); return a; }, hasAttributes() { return $.attrAt(this, 0) !== null; },
  getAttributeNS(ns, k) { return this.getAttribute(k); }, setAttributeNS(ns, k, v) { setAttr(this, k, v); }, removeAttributeNS(ns, k) { noAttr(this, k); }, hasAttributeNS(ns, k) { return this.hasAttribute(k); },
  getAttributeNode(k) { return this.hasAttribute(k) ? new Attr(this, low(k)) : null; }, setAttributeNode(a) { setAttr(this, a.name, a.value); a.ownerElement = this; return null; },
  get attributes() { const a = this.getAttributeNames().map(k => new Attr(this, k)); for (const x of a) if (!(x.name in a)) set(a, x.name, x); set(a, "getNamedItem", k => a.find(x => x.name === low(k)) || null); set(a, "item", i => a[i] || null); return a; },
  matches(s) { if ($.marks) $.marks(s); const r = $.fits(this, String(s)); if (r === undefined) fail("SyntaxError", "'" + s + "' is not a valid selector."); return r; }, webkitMatchesSelector(s) { return this.matches(s); },
  closest(s) { let n = this; while (n && n.nodeType === 1) { if (n.matches(s)) return n; n = n.parentNode; } return null; },
  getBoundingClientRect() { const [x, y, w, h] = boxOf(this); return new DOMRect(x, y - G.scrollY, w, h); }, getClientRects() { return $.box(this) ? [this.getBoundingClientRect()] : []; }, checkVisibility() { return !!$.box(this); },
  get clientWidth() { return isBody(this) ? G.innerWidth : Math.max(0, Math.round(boxOf(this)[2] - border(this, "left") - border(this, "right"))); }, get clientHeight() { return this === doc.documentElement ? G.innerHeight : Math.max(0, Math.round(boxOf(this)[3] - border(this, "top") - border(this, "bottom"))); },
  get clientTop() { return border(this, "top"); }, get clientLeft() { return border(this, "left"); }, get scrollWidth() { return isBody(this) ? $.view(4) : scrollSize(this, 0); }, get scrollHeight() { return isBody(this) ? $.view(5) : scrollSize(this, 1); },
  get scrollTop() { return isBody(this) ? G.scrollY : 0; }, set scrollTop(y) { if (isBody(this)) $.scroll(+y); }, get scrollLeft() { return 0; }, set scrollLeft(x) {},
  scrollIntoView(o) { const b = boxOf(this), h = G.innerHeight, block = o === false ? "end" : o && o.block || "start"; $.scroll(block === "center" ? b[1] - (h - b[3]) / 2 : block === "end" ? b[1] + b[3] - h : block === "nearest" ? b[1] < G.scrollY ? b[1] : b[1] + b[3] > G.scrollY + h ? b[1] + b[3] - h : G.scrollY : b[1]); },
  scrollTo() { if (isBody(this)) G.scrollTo(...arguments); }, scrollBy() { if (isBody(this)) G.scrollBy(...arguments); }, setPointerCapture(id) { const t = down.get(id); if (t) t.captured = this; }, releasePointerCapture(id) { const t = down.get(id); if (t) t.captured = null; }, hasPointerCapture(id) { return down.get(id)?.captured === this; },
  animate() { const a = new EventTarget(); a.finished = Promise.resolve(a); a.currentTime = 0; a.playState = "finished"; for (const k of ["play", "pause", "cancel", "finish", "reverse"]) a[k] = () => {}; G.setTimeout(() => { if (a.onfinish) a.onfinish(new Event("finish")); fire(a, "finish"); }, 0); return a; }, getAnimations() { return []; },
  requestFullscreen() { return Promise.reject(new TypeError("fullscreen is not there")); }, attachShadow() { fail("NotSupportedError", "attachShadow is not there yet"); } });
const border = (n, side) => { const v = parseFloat($.seen(n, "border-" + side + "-width")); return v || 0; };
// properties that only show an attribute: names, then their kind
const mirror = (Kind, list, get1, set1) => { for (const s of words(list)) { const [p, a = low(p)] = s.split(":"); get(P(Kind), p, function () { return get1($.attr(this, a), this); }, function (v) { set1(this, a, v); }); } };
const text = (Kind, list) => mirror(Kind, list, v => v || "", setAttr), flag = (Kind, list) => mirror(Kind, list, v => v !== null, (n, a, v) => v ? setAttr(n, a, "") : noAttr(n, a));
const number = (Kind, list, usual = 0) => mirror(Kind, list, v => { const n = parseInt(v); return n === n ? n : usual; }, (n, a, v) => setAttr(n, a, Math.trunc(v) || 0)), link = (Kind, list) => mirror(Kind, list, v => v === null ? "" : absolute(v) || v, setAttr);
text("HTMLElement", "title lang dir accessKey enterKeyHint inputMode nonce"); flag("HTMLElement", "hidden inert autofocus"); 
gets(P("SVGElement"), { get style() { return kept(this, STYLE, () => styleOf(this)); }, get dataset() { return kept(this, DATA, () => dataOf(this)); }, get ownerSVGElement() { return this.parentNode?.closest?.("svg") || null; }, get className() { return { baseVal: $.attr(this, "class") || "", animVal: "" }; }, focus() {}, blur() {},
  getBBox() { return this.getBoundingClientRect(); } });
const round = (n, i) => Math.round(boxOf(n)[i]);
gets(P("HTMLElement"), {
  get style() { return kept(this, STYLE, () => styleOf(this)); }, set style(s) { this.style.cssText = s; }, get dataset() { return kept(this, DATA, () => dataOf(this)); },
  get innerText() { return lined(this); }, set innerText(s) { const f = $.fragment(); String(s).split("\n").forEach((l, i) => { if (i) $.put($.make("br", 0), f, null); if (l) $.put($.text(l), f, null); }); this.replaceChildren(f); }, get outerText() { return this.innerText; },
  get tabIndex() { const v = parseInt($.attr(this, "tabindex")); return v === v ? v : canFocus(this) ? 0 : -1; }, set tabIndex(v) { setAttr(this, "tabindex", v); },
  get contentEditable() { return $.attr(this, "contenteditable") ?? "inherit"; }, set contentEditable(v) { setAttr(this, "contenteditable", v); }, get isContentEditable() { return !!this.closest('[contenteditable=""],[contenteditable=true]'); },
  get draggable() { return $.attr(this, "draggable") === "true"; }, set draggable(v) { setAttr(this, "draggable", !!v); }, get translate() { return true; }, get spellcheck() { return $.attr(this, "spellcheck") !== "false"; }, set spellcheck(v) { setAttr(this, "spellcheck", !!v); },
  get offsetWidth() { return round(this, 2); }, get offsetHeight() { return round(this, 3); },
  get offsetParent() { if (!$.box(this) || isBody(this)) return null; for (let n = this.parentElement; n; n = n.parentElement) if (n === doc.body || $.seen(n, "position") !== "static" || ["td", "th", "table"].includes(n.localName)) return n; return null; },
  get offsetTop() { const p = this.offsetParent, y = boxOf(this)[1]; return Math.round(p && p !== doc.body ? y - boxOf(p)[1] - border(p, "top") : y); }, get offsetLeft() { const p = this.offsetParent, x = boxOf(this)[0]; return Math.round(p && p !== doc.body ? x - boxOf(p)[0] - border(p, "left") : x); },
  click() { if (!this.disabled) clickOn(this, false); }, focus() { focus(this); }, blur() { if (focused === this) focus(null); }, attachInternals() { return { setFormValue() {}, setValidity() {}, states: new Set() }; } });
const lined = n => { if (n.nodeType === 3) return n.data; if (n.nodeType !== 1 && n.nodeType !== 11) return ""; if (n.nodeType === 1) { if (n.localName === "br") return "\n"; if (["script", "style", "template", "head", "noscript"].includes(n.localName) || n.isConnected && $.seen(n, "display") === "none") return ""; }
  let s = ""; const pre = n.nodeType === 1 && String($.seen(n, "white-space")).startsWith("pre");
  for (const c of kids(n)) { const b = c.nodeType === 1 && ["block", "flex", "grid", "table", "list-item", "table-row"].includes($.seen(c, "display")); let t = lined(c); if (c.nodeType === 3 && !pre) { t = (t[0] <= " " ? " " : "") + words(t).join(" ") + (t.length > 1 && t[t.length - 1] <= " " && words(t).length ? " " : ""); if (!s || s.endsWith("\n") || s.endsWith(" ")) t = t.trimStart(); }
    if (b) { s = s.trimEnd(); if (s && !s.endsWith("\n")) s += "\n"; s += t; if (c.nextSibling) s += "\n"; } else s += t; }
  return s.trimEnd ? s.trimEnd() : s; };

// --- the elements that can do more ---
text("HTMLAnchorElement", "target rel download type hreflang referrerPolicy ping"); link("HTMLAnchorElement", "href"); text("HTMLLinkElement", "rel type media as crossOrigin integrity"); link("HTMLLinkElement", "href"); flag("HTMLLinkElement", "disabled"); text("HTMLStyleElement", "media type"); text("HTMLMetaElement", "name content httpEquiv:http-equiv");
text("HTMLImageElement", "alt srcset sizes loading decoding crossOrigin useMap referrerPolicy"); link("HTMLImageElement", "src"); text("HTMLScriptElement", "type charset crossOrigin integrity referrerPolicy"); link("HTMLScriptElement", "src"); flag("HTMLScriptElement", "defer noModule"); link("HTMLIFrameElement", "src"); text("HTMLIFrameElement", "name srcdoc allow width height");
text("HTMLInputElement", "name placeholder pattern min max step accept autocomplete defaultValue:value formAction list alt"); flag("HTMLInputElement", "disabled required readOnly multiple defaultChecked:checked"); link("HTMLInputElement", "src"); number("HTMLInputElement", "maxLength minLength", -1); number("HTMLInputElement", "size", 20);
text("HTMLTextAreaElement", "name placeholder wrap autocomplete"); flag("HTMLTextAreaElement", "disabled required readOnly"); number("HTMLTextAreaElement", "rows", 2); number("HTMLTextAreaElement", "cols", 20); number("HTMLTextAreaElement", "maxLength", -1); text("HTMLButtonElement", "name value"); flag("HTMLButtonElement", "disabled");
text("HTMLSelectElement", "name autocomplete"); flag("HTMLSelectElement", "disabled required multiple"); flag("HTMLOptionElement", "disabled defaultSelected:selected"); flag("HTMLOptGroupElement", "disabled"); text("HTMLOptGroupElement", "label"); text("HTMLLabelElement", "htmlFor:for"); flag("HTMLFieldSetElement", "disabled"); flag("HTMLDetailsElement", "open"); flag("HTMLDialogElement", "open");
text("HTMLFormElement", "name target enctype acceptCharset:accept-charset"); flag("HTMLFormElement", "noValidate"); number("HTMLCanvasElement", "width", 300); number("HTMLCanvasElement", "height", 150); number("HTMLTableCellElement", "colSpan rowSpan", 1); number("HTMLLIElement", "value"); number("HTMLOListElement", "start", 1);
link("HTMLMediaElement", "src"); text("HTMLMediaElement", "preload crossOrigin"); flag("HTMLMediaElement", "autoplay loop controls defaultMuted:muted"); link("HTMLVideoElement", "poster"); flag("HTMLVideoElement", "playsInline"); number("HTMLVideoElement", "width height"); link("HTMLSourceElement", "src"); text("HTMLSourceElement", "type srcset media sizes");
{ const parts = {}; for (const k of ["protocol", "host", "hostname", "port", "pathname", "search", "hash", "username", "password"]) O.defineProperty(parts, k, { get() { try { return new URL(this.href)[k]; } catch (e) { return k === "protocol" ? ":" : ""; } }, set(v) { const u = new URL(this.href); u[k] = v; this.href = u.href; }, enumerable: true, configurable: true }); gets(P("HTMLAnchorElement"), parts); }
gets(P("HTMLAnchorElement"), { get origin() { try { return new URL(this.href).origin; } catch (e) { return ""; } }, get text() { return this.textContent; }, set text(s) { this.textContent = s; }, toString() { return this.href; }, get relList() { return kept(this, CLASSES + "r", () => new DOMTokenList(this, "rel")); } });
gets(P("HTMLLinkElement"), { get sheet() { return null; }, get relList() { return kept(this, CLASSES + "r", () => new DOMTokenList(this, "rel")); } });
gets(P("HTMLScriptElement"), { get text() { return this.textContent; }, set text(s) { this.textContent = s; }, get async() { return this[RAN + "a"] ?? ($.attr(this, "async") !== null || fresh.has(this)); }, set async(v) { set(this, RAN + "a", !!v); v ? setAttr(this, "async", "") : noAttr(this, "async"); } });
gets(P("HTMLStyleElement"), { get sheet() { return kept(this, STYLE + "h", () => new CSSStyleSheet(this)); } });
class CSSStyleSheet { constructor(owner) { set(this, "\x01n", owner instanceof Node ? owner : null); set(this, "\x01r", []); this.disabled = false; } get ownerNode() { return this["\x01n"]; } get cssRules() { return this["\x01r"].map(cssText => ({ cssText, selectorText: cssText.split("{")[0].trim(), type: 1 })); } get rules() { return this.cssRules; }
  insertRule(s, i = 0) { this["\x01r"].splice(i, 0, String(s)); if (this["\x01n"]) put(this["\x01n"], $.text(String(s))); return i; } deleteRule(i) { this["\x01r"].splice(i, 1); } replaceSync(s) { this["\x01r"] = [String(s)]; } replace(s) { this.replaceSync(s); return Promise.resolve(this); } }
gets(P("HTMLTemplateElement"), { get content() { return kept(this, CONTENT, () => { const f = $.fragment(); opened.add(this); for (const c of kids(this)) $.put(c, f, null); return f; }); } });
gets(P("HTMLImageElement"), { get width() { return parseInt($.attr(this, "width")) || round(this, 2) || this.naturalWidth; }, set width(v) { setAttr(this, "width", v); }, get height() { return parseInt($.attr(this, "height")) || round(this, 3) || this.naturalHeight; }, set height(v) { setAttr(this, "height", v); },
  get complete() { return this[RAN] !== 1; }, get naturalWidth() { return this[RAN]?.w || 0; }, get naturalHeight() { return this[RAN]?.h || 0; }, get currentSrc() { return this.src; }, get x() { return round(this, 0); }, get y() { return round(this, 1); }, decode() { return new Promise((ok, no) => { if (this[RAN] !== 1) return this.naturalWidth ? ok() : no(new DOMException("The source image cannot be decoded.", "EncodingError")); this.addEventListener("load", () => ok()); this.addEventListener("error", () => no(new DOMException("The source image cannot be decoded.", "EncodingError"))); }); } });
const contexts = O.create(null);                                          // what getContext knows: (0, canvas, options) -> the context, (1, canvas): its width or height was written
gets(P("HTMLCanvasElement"), { getContext(kind, o) { const f = contexts[kind]; return f ? f(0, this, o) : null; }, toDataURL() { return "data:,"; }, toBlob(f) { G.setTimeout(f, 0, null); } });
// Media is decoded only on hosts that have a real playback bridge.
const MEDIA = "\x01media", mediaEntries = new Set(), mediaEvents = words("loadstart loadedmetadata loadeddata canplay canplaythrough play playing pause ended timeupdate seeking seeked durationchange error waiting");
let mediaTimer = 0;
const mediaError = () => new DOMException("The media source is not supported.", "NotSupportedError");
const mediaProp = (n, i, d) => n[MEDIA]?.state?.[i] ?? d;
const mediaSource = n => {
  let raw = $.attr(n, "src");
  if (raw === null) {
    for (const source of n.children) {
      if (source.localName !== "source") continue;
      const src = $.attr(source, "src"), type = $.attr(source, "type"), query = $.attr(source, "media");
      if (!src || type && !n.canPlayType(type) || query && !G.matchMedia(query).matches) continue;
      raw = src; break;
    }
  }
  return !raw ? "" : raw.startsWith("data:") ? raw : absolute(raw);
};
const mediaData = src => {
  if (src.startsWith("data:") && src.includes(";base64,")) return Promise.resolve(src);
  if (src.startsWith("data:") || src.startsWith("blob:")) { const r = inline(src); return r ? Promise.resolve("data:" + lines(r.head)[0]?.[1].split(";")[0] + ";base64," + btoa(r.body)) : Promise.reject(mediaError()); }
  if (new URL(src).origin !== location.origin) return Promise.reject(mediaError());
  return fetch(src, { mode: "same-origin" }).then(r => { if (!r.ok) throw mediaError(); return r.blob(); }).then(b => {
    if (b.size > 1500000) throw mediaError();
    let type = b.type.split(";")[0]; if (!type.startsWith("audio/") && !type.startsWith("video/")) {
      const ext = low(new URL(src).pathname).split(".").pop();
      type = { wav: "audio/wav", mp3: "audio/mpeg", m4a: "audio/mp4", oga: "audio/ogg", ogg: "audio/ogg", ogv: "video/ogg", webm: "video/webm", mp4: "video/mp4" }[ext];
    }
    if (!type) throw mediaError(); return "data:" + type + ";base64," + btoa(b["\x01b"]);
  });
};
const mediaCommand = (n, op, value = 0) => { const r = n[MEDIA]; if (r?.id) $.mediaOp(r.id, op, value); };
const releaseMedia = n => { const r = n[MEDIA]; if (!r) return; if (r.id) $.mediaOp(r.id, 7, 0); r.play?.no(new DOMException("The media load was interrupted.", "AbortError")); mediaEntries.delete(n); n[MEDIA] = null; };
const mediaPoll = () => {
  for (const n of [...mediaEntries]) {
    const r = n[MEDIA]; if (!r?.id) continue; const state = $.mediaState(r.id); if (!state) continue; r.state = state;
    for (let i = 0; i < mediaEvents.length && n[MEDIA] === r; i++) if (state[9] & 1 << i) fire(n, mediaEvents[i]);
    if (r.play && (state[8] === 2 || state[8] < 0 || state[7])) { const p = r.play; r.play = null;
      if (state[8] === 2) p.ok(); else p.no(state[8] === -1 ? new DOMException("Playback needs a user gesture.", "NotAllowedError") : mediaError()); }
  }
  if (!mediaEntries.size) { clearInterval(mediaTimer); mediaTimer = 0; }
};
const loadMedia = (n, force = false) => {
  if (!$.mediaLoad) return Promise.reject(mediaError()); const src = mediaSource(n); if (!src) return Promise.reject(mediaError());
  if (!force && n[MEDIA]?.src === src) return n[MEDIA].ready;
  releaseMedia(n); const r = { src, id: 0, state: null, play: null }; set(n, MEDIA, r); mediaEntries.add(n);
  r.ready = Promise.resolve().then(() => mediaData(src)).then(data => {
    if (n[MEDIA] !== r) throw new DOMException("The media load was interrupted.", "AbortError");
    r.id = $.mediaLoad(n, data, (n.localName === "video" ? 1 : 0) | (n.muted ? 2 : 0) | (n.loop ? 4 : 0));
    if (!r.id) throw mediaError();
    mediaCommand(n, 4, Math.round(n.volume * 1000)); mediaCommand(n, 5, Math.round(n.playbackRate * 1000));
    if (n["\x01seek"] !== undefined) mediaCommand(n, 2, Math.round(n["\x01seek"] * 1000));
    if (!mediaTimer) mediaTimer = setInterval(mediaPoll, 50); return r;
  }).catch(e => { if (n[MEDIA] === r) { r.state = [1, 0, 3, -1, 0, 0, 0, 4]; mediaEntries.delete(n); fire(n, "error"); } throw e; });
  return r.ready;
};
const preloadMedia = n => { if ($.mediaLoad && mediaSource(n) && n.preload !== "none") loadMedia(n).catch(() => {}); };
gets(P("HTMLMediaElement"), {
  play() { return loadMedia(this).then(r => { if (r.play) return r.play.promise; if (r.state && !(r.state[0] & 1)) return;
    const p = {}; p.promise = new Promise((ok, no) => { p.ok = ok; p.no = no; }); r.play = p; mediaCommand(this, 0); return p.promise; }); },
  pause() { mediaCommand(this, 1); }, load() { if ($.mediaLoad) loadMedia(this, true).catch(() => {}); },
  canPlayType(t) { const type = low(t).split(";")[0].trim(); return $.mediaLoad && ($.mediaCanPlayType ? $.mediaCanPlayType(type) : ["audio/wav","audio/wave","audio/x-wav","audio/mpeg","audio/mp4","audio/ogg","audio/webm","video/mp4","video/webm","video/ogg"].includes(type)) ? "maybe" : ""; },
  get paused() { return !!(mediaProp(this, 0, 1) & 1); }, get ended() { return !!(mediaProp(this, 0, 1) & 2); },
  get duration() { const ms = mediaProp(this, 3, -1); return ms < 0 ? NaN : ms / 1000; },
  get currentTime() { return mediaProp(this, 4, (this["\x01seek"] || 0) * 1000) / 1000; },
  set currentTime(v) { v = +v; if (!Number.isFinite(v) || v < 0) throw new TypeError("invalid time"); set(this, "\x01seek", v); mediaCommand(this, 2, Math.round(v * 1000)); },
  get readyState() { return mediaProp(this, 1, 0); }, get networkState() { return mediaProp(this, 2, $.mediaLoad ? 0 : 3); },
  get currentSrc() { return this[MEDIA]?.src || ""; },
  get muted() { return this["\x01muted"] ?? this.defaultMuted; }, set muted(v) { set(this, "\x01muted", !!v); mediaCommand(this, 3, +!!v); },
  get volume() { return this[VAL] ?? 1; }, set volume(v) { v = +v; if (!(v >= 0 && v <= 1)) fail("IndexSizeError", "volume is outside [0,1]"); set(this, VAL, v); mediaCommand(this, 4, Math.round(v * 1000)); },
  get playbackRate() { return this["\x01rate"] ?? 1; }, set playbackRate(v) { v = +v; if (!(v >= .25 && v <= 4)) fail("NotSupportedError", "unsupported playback rate"); set(this, "\x01rate", v); mediaCommand(this, 5, Math.round(v * 1000)); },
  get buffered() { const s = this[MEDIA]?.state, length = s?.[15] ? 1 : 0; return { length, start(i) { if (i !== 0 || !length) fail("IndexSizeError", "no such range"); return s[13] / 1000; }, end(i) { if (i !== 0 || !length) fail("IndexSizeError", "no such range"); return s[14] / 1000; } }; }, get error() { const code = mediaProp(this, 7, 0); return code ? { code, message: "media error" } : null; }, addTextTrack() { return {}; }
});
gets(P("HTMLVideoElement"), { get videoWidth() { return mediaProp(this, 5, 0); }, get videoHeight() { return mediaProp(this, 6, 0); } });
gets(P("HTMLIFrameElement"), { get contentWindow() { return null; }, get contentDocument() { return null; } });
const rowsOf = n => found(n, "tr", true);
gets(P("HTMLTableElement"), { get rows() { return live(() => rowsOf(this)); }, get tBodies() { return live(() => kids(this).filter(n => n.localName === "tbody")); }, get tHead() { return kids(this).find(n => n.localName === "thead") || null; }, get tFoot() { return kids(this).find(n => n.localName === "tfoot") || null; }, get caption() { return kids(this).find(n => n.localName === "caption") || null; },
  insertRow(i = -1) { const r = $.make("tr", 0), l = rowsOf(this), at = i < 0 ? null : l[i]; if (at) put(at.parentNode, r, at); else { let b = l.length ? l[l.length - 1].parentNode : this.querySelector("tbody"); if (!b) put(this, b = $.make("tbody", 0)); put(b, r); } return r; }, deleteRow(i) { const l = rowsOf(this); out(l[i < 0 ? l.length - 1 : i]); }, createTBody() { return put(this, $.make("tbody", 0)); }, createTHead() { return this.tHead || put(this, $.make("thead", 0), this.firstChild); } });
gets(P("HTMLTableSectionElement"), { get rows() { return live(() => rowsOf(this)); }, insertRow(i = -1) { return put(this, $.make("tr", 0), i < 0 ? null : rowsOf(this)[i] || null); }, deleteRow(i) { const l = rowsOf(this); out(l[i < 0 ? l.length - 1 : i]); } });
gets(P("HTMLTableRowElement"), { get cells() { return live(() => kids(this).filter(n => n.localName === "td" || n.localName === "th")); }, get rowIndex() { const t = this.closest("table"); return t ? rowsOf(t).indexOf(this) : -1; }, get sectionRowIndex() { return rowsOf(this.parentNode).indexOf(this); }, insertCell(i = -1) { return put(this, $.make("td", 0), i < 0 ? null : this.cells[i] || null); }, deleteCell(i) { out(this.cells[i < 0 ? this.cells.length - 1 : i]); } });
gets(P("HTMLTableCellElement"), { get cellIndex() { return [...this.parentNode.cells].indexOf(this); } });
gets(P("HTMLDialogElement"), { show() { this.open = true; }, showModal() { this.open = true; }, close(v) { if (v !== undefined) this.returnValue = v; this.open = false; soon(() => fire(this, "close")); } });
gets(P("HTMLLabelElement"), { get control() { const id = this.htmlFor; return id ? doc.getElementById(id) : found(this, "input,select,textarea,button", false); }, get form() { return this.closest("form"); } });
gets(P("HTMLTitleElement"), { get text() { return this.textContent; }, set text(s) { this.textContent = s; } });

// --- forms ---
const typeOf = n => n.type, isBox = n => n.localName === "input" && (typeOf(n) === "checkbox" || typeOf(n) === "radio"), TYPES = words("button checkbox color date datetime-local email file hidden image month number password radio range reset search submit tel text time url week");
const isText = n => n.localName === "textarea" || n.localName === "input" && !words("button checkbox color file hidden image radio range reset submit").includes(typeOf(n));
const valueMode = n => n.localName === "textarea" || n.localName === "input" && !words("button checkbox file hidden image radio reset submit").includes(typeOf(n));
const selects = n => n.localName === "textarea" || n.localName === "input" && words("text search url tel password").includes(typeOf(n));     // they have a selection
const isSubmit = n => n && n.nodeType === 1 && (n.localName === "button" ? typeOf(n) === "submit" : n.localName === "input" && (typeOf(n) === "submit" || typeOf(n) === "image"));
const formOf = n => { const id = $.attr(n, "form"); return id !== null ? doc.getElementById(id) : n.closest("form"); };
const fields = form => { const r = form.getRootNode(), l = found(r.nodeType === 9 || r.nodeType === 11 ? r : form, "button,fieldset,input,object,output,select,textarea", true).filter(e => typeOf(e) !== "image" && formOf(e) === form); nameForm(form, l); return l; };
const nameForm = (form, l) => { for (const n of l) for (const k of [n.id, $.attr(n, "name")]) if (k && !(k in form)) get(form, k, function () { return this.elements.namedItem(k) ?? undefined; }); };
const off = n => { if ($.attr(n, "disabled") !== null) return true; for (let f = n.parentElement; f; f = f.parentElement) if (f.localName === "fieldset" && $.attr(f, "disabled") !== null) { const l = [...f.children].find(c => c.localName === "legend"); if (!l || !l.contains(n)) return true; } return false; };
// --- values of the types: a text <-> a number (ms for dates and times, months for month); step: what 1 of the step attribute is, usual: the step without one
const NUM = /^-?(\d+(\.\d+)?|\.\d+)([eE][-+]?\d+)?$/, pad0 = (n, k = 2) => String(n).padStart(k, "0"), utc = (y, m, d) => { const t = new Date(0); t.setUTCFullYear(y, m, d); return t.getTime(); };
const days = (y, m) => new Date(utc(y, m, 0)).getUTCDate(), year = y => pad0(y, 4);
const ymd = s => { const m = /^(\d{4,})-(\d\d)-(\d\d)$/.exec(s); if (!m) return NaN; const y = +m[1], mo = +m[2], d = +m[3]; return y > 0 && mo >= 1 && mo <= 12 && d >= 1 && d <= days(y, mo) ? utc(y, mo - 1, d) : NaN; };
const hms = s => { const m = /^(\d\d):(\d\d)(?::(\d\d)(?:\.(\d{1,3}))?)?$/.exec(s); if (!m || +m[1] > 23 || +m[2] > 59 || m[3] && +m[3] > 59) return NaN; return ((+m[1] * 60 + +m[2]) * 60 + +(m[3] || 0)) * 1000 + +((m[4] || "") + "00").slice(0, 3); };
const day = t => { const d = new Date(t); return year(d.getUTCFullYear()) + "-" + pad0(d.getUTCMonth() + 1) + "-" + pad0(d.getUTCDate()); };
const clock = t => { t = Math.round(t); const ms = t % 1000, s = Math.floor(t / 1000) % 60, m = Math.floor(t / 6e4) % 60, h = Math.floor(t / 36e5) % 24; return pad0(h) + ":" + pad0(m) + (s || ms ? ":" + pad0(s) + (ms ? "." + pad0(ms, 3).replace(/0+$/, "") : "") : ""); };
const week1 = y => { const j4 = utc(y, 0, 4); return j4 - ((new Date(j4).getUTCDay() + 6) % 7) * 864e5; };
const weeks = y => { const d = new Date(utc(y, 0, 1)).getUTCDay(), leap = days(y, 2) === 29; return d === 4 || leap && d === 3 ? 53 : 52; };
const KIND = { number: { read: s => NUM.test(s) ? +s : NaN, write: n => String(n), step: 1, usual: 1 },
  date: { read: ymd, write: day, step: 864e5, usual: 1, date: 1 },
  month: { read: s => { const m = /^(\d{4,})-(\d\d)$/.exec(s); return m && +m[1] > 0 && +m[2] >= 1 && +m[2] <= 12 ? (+m[1] - 1970) * 12 + +m[2] - 1 : NaN; }, write: n => { const y = 1970 + Math.floor(n / 12); return year(y) + "-" + pad0(n - (y - 1970) * 12 + 1); }, step: 1, usual: 1, date: 1 },
  week: { read: s => { const m = /^(\d{4,})-W(\d\d)$/.exec(s); return m && +m[1] > 0 && +m[2] >= 1 && +m[2] <= weeks(+m[1]) ? week1(+m[1]) + (m[2] - 1) * 6048e5 : NaN; }, write: t => { let y = new Date(t + 3 * 864e5).getUTCFullYear(); return year(y) + "-W" + pad0(Math.floor((t - week1(y)) / 6048e5) + 1); }, step: 6048e5, usual: 1, base: -2592e5, date: 1 },
  time: { read: hms, write: clock, step: 1000, usual: 60 },
  "datetime-local": { read: s => { const m = /^(\d{4,}-\d\d-\d\d)[T ](.*)$/.exec(s); return m ? ymd(m[1]) + hms(m[2]) : NaN; }, write: t => day(Math.floor(t / 864e5) * 864e5) + "T" + clock(((t % 864e5) + 864e5) % 864e5), step: 1000, usual: 60 } };
KIND.range = KIND.number;
const kindOf = n => n.localName === "input" && KIND[typeOf(n)];
const COLORS = { black: "#000000", white: "#ffffff", red: "#ff0000", green: "#008000", blue: "#0000ff", yellow: "#ffff00", gray: "#808080", grey: "#808080", silver: "#c0c0c0", maroon: "#800000", purple: "#800080", fuchsia: "#ff00ff", lime: "#00ff00", olive: "#808000", navy: "#000080", teal: "#008080", aqua: "#00ffff", orange: "#ffa500" };
const bounds = n => { const k = kindOf(n), r = typeOf(n) === "range", min = k.read($.attr(n, "min") ?? ""), max = k.read($.attr(n, "max") ?? ""), lo = r && !(min === min) ? 0 : min, hi = r && !(max === max) ? 100 : max;
  return [lo, r && hi < lo ? lo : hi]; };
const stepOf = n => { const k = kindOf(n), s = low($.attr(n, "step") ?? ""); if (s === "any") return 0; const v = NUM.test(s) ? +s : NaN; return (v > 0 ? v : k.usual) * k.step; };
const baseOf = n => { const k = kindOf(n), m = k.read($.attr(n, "min") ?? ""); if (m === m) return m; const v = k.read($.attr(n, "value") ?? ""); return v === v ? v : k.base || 0; };
const fit = x => +x.toPrecision(15);
const clean = (n, v) => { // what the value of a field of this type may be
  if (n.localName === "textarea") return v; const t = typeOf(n), k = KIND[t];
  if (words("text search tel password").includes(t)) return v.replace(/[\r\n]/g, ""); if (t === "url") return v.replace(/[\r\n]/g, "").trim();
  if (t === "email") { v = v.replace(/[\r\n]/g, ""); return n.multiple ? v.split(",").map(s => s.trim()).join(",") : v.trim(); }
  if (t === "color") { const c = low(v.trim()); return /^#[0-9a-f]{6}$/.test(c) ? c : COLORS[c] || "#000000"; }
  if (t === "range") { const [lo, hi] = bounds(n), s = stepOf(n), b = baseOf(n); let x = NUM.test(v) ? +v : hi < lo ? lo : lo + (hi - lo) / 2; x = Math.min(Math.max(x, lo), hi);
    if (s) { x = b + Math.round((x - b) / s) * s; if (x > hi) x -= s; if (x < lo) x += s; } return String(fit(x)); }
  if (t === "datetime-local") { const x = k.read(v); return x === x ? k.write(x) : ""; }
  if (k) return k.read(v) === k.read(v) ? v : ""; return v; };
// --- validity ---
const STATES = words("valueMissing typeMismatch patternMismatch tooLong tooShort rangeUnderflow rangeOverflow stepMismatch badInput customError valid");
const MAIL = /^[a-zA-Z0-9.!#$%&'*+\/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$/;
const checks = n => { const k = n.localName; if (k === "fieldset" || k === "output" || k === "object" || off(n) || n.closest("datalist")) return false;
  if (k === "button") return typeOf(n) === "submit"; if (k === "input" && words("hidden reset button").includes(typeOf(n))) return false;
  return !((k === "textarea" || k === "input" && isText(n)) && $.attr(n, "readonly") !== null); };
const group = n => { const f = formOf(n); return found(f || n.getRootNode(), 'input[type=radio][name="' + CSS.escape(n.name) + '"]', true).filter(o => formOf(o) === f); };
const regex = p => { try { return new RegExp("^(?:" + p + ")$", "v"); } catch (e) { try { return new RegExp("^(?:" + p + ")$", "u"); } catch (e) { return null; } } };
const states = n => { // -> the flags, all false if it does not take part
  const s = {}; for (const k of STATES) s[k] = false; s.customError = !!n[VAL + "e"]; const on = checks(n), k = n.localName, t = typeOf(n), v = n.value, kind = kindOf(n);
  if (on) { const need = $.attr(n, "required") !== null;
    if (k === "select") { const o = n.selectedOptions[0], first = optionsOf(n)[0]; s.valueMissing = need && (!o || !n.multiple && (n.size || 1) === 1 && o === first && first.parentElement === n && first.value === ""); }
    else if (t === "checkbox") s.valueMissing = need && !n.checked; else if (t === "radio") { const g = n.name ? group(n) : [n]; s.valueMissing = g.some(o => $.attr(o, "required") !== null) && !g.some(o => o.checked); }
    else if (t === "file") s.valueMissing = need; else if (valueMode(n) && t !== "range" && t !== "color") s.valueMissing = need && v === "";
    const each = t === "email" && n.multiple ? v.split(",") : [v];
    if (v !== "" && t === "email") s.typeMismatch = !each.every(e => MAIL.test(e)); if (v !== "" && t === "url") { try { new URL(v); } catch (e) { s.typeMismatch = true; } }
    const p = $.attr(n, "pattern"); if (p !== null && v !== "" && words("text search url tel email password").includes(t)) { const r = regex(p); s.patternMismatch = !!r && !each.every(e => r.test(e)); }
    if (n[VAL + "u"] && isText(n)) { const most = n.maxLength, least = n.minLength; s.tooLong = most >= 0 && v.length > most; s.tooShort = least > 0 && v !== "" && v.length < least; }
    if (kind && t !== "range" && v !== "") { const x = kind.read(v), [lo, hi] = bounds(n), st = stepOf(n); s.rangeUnderflow = x < lo; s.rangeOverflow = x > hi; if (st) { const q = (x - baseOf(n)) / st; s.stepMismatch = Math.abs(q - Math.round(q)) > 1e-9; } } }
  s.valid = !STATES.some(k => k !== "valid" && s[k]); return s; };
const shown = (n, x) => { const k = kindOf(n); if (typeOf(n) === "date") { const d = new Date(x); return (d.getUTCMonth() + 1) + "/" + d.getUTCDate() + "/" + d.getUTCFullYear(); } return typeOf(n) === "number" || typeOf(n) === "range" ? String(fit(x)) : k.write(x); };
const marked = new Map(); let marking = 0;
const remark = () => { marking = 0; if (!$.mark) return; const seen = new Set(), bad = new Set();
  for (const n of found(doc, "input,select,textarea,button", true)) { const w = checks(n), i = w ? states(n).valid ? 0 : 1 : -1; seen.add(n); if (marked.get(n) !== i) { marked.set(n, i); $.mark(n, i); }
    if (i === 1) for (let p = n.parentElement; p; p = p.parentElement) if (p.localName === "fieldset") bad.add(p); if (i === 1 && formOf(n)) bad.add(formOf(n)); }
  for (const n of found(doc, "form,fieldset", true)) { const i = bad.has(n) ? 1 : 0; seen.add(n); if (marked.get(n) !== i) { marked.set(n, i); $.mark(n, i); } }
  for (const n of marked.keys()) if (!seen.has(n)) marked.delete(n); };
const touched = () => { if (!marking++) soon(remark); };
$.marks = sel => { if (/valid/.test(sel)) remark(); };
const message = n => { if (!checks(n)) return ""; const s = states(n), t = typeOf(n), v = n.value, k = kindOf(n);
  if (s.customError) return n[VAL + "e"];
  if (s.valueMissing) return t === "checkbox" ? "Please check this box if you want to proceed." : t === "radio" ? "Please select one of these options." : n.localName === "select" ? "Please select an item in the list." : t === "file" ? "Please select a file." : "Please fill out this field.";
  if (s.typeMismatch) { if (t === "url") return "Please enter a URL."; const e = n.multiple ? v.split(",").find(e => !MAIL.test(e)) : v, at = e.indexOf("@");
    return at < 0 ? "Please include an '@' in the email address. '" + e + "' is missing an '@'." : !at ? "Please enter a part followed by '@'. '" + e + "' is incomplete." : at === e.length - 1 ? "Please enter a part following '@'. '" + e + "' is incomplete." : "Please enter an email address."; }
  if (s.patternMismatch) return "Please match the requested format.";
  if (s.tooLong) return "Please shorten this text to " + n.maxLength + " characters or less (you are currently using " + v.length + " characters).";
  if (s.tooShort) return "Please lengthen this text to " + n.minLength + " characters or more (you are currently using " + v.length + " characters).";
  const [lo, hi] = k ? bounds(n) : [], dated = k && k.date || t === "time" || t === "datetime-local";
  if (s.rangeUnderflow) return dated ? "Value must be " + shown(n, lo) + " or later." : "Value must be greater than or equal to " + shown(n, lo) + ".";
  if (s.rangeOverflow) return dated ? "Value must be " + shown(n, hi) + " or earlier." : "Value must be less than or equal to " + shown(n, hi) + ".";
  if (s.stepMismatch) { const st = stepOf(n), b = baseOf(n), x = k.read(v), a = b + Math.floor((x - b) / st) * st, c = a + st;
    return "Please enter a valid value. " + (c > hi ? "The nearest valid value is " + shown(n, a) + "." : "The two nearest valid values are " + shown(n, a) + " and " + shown(n, c) + "."); }
  return ""; };
class ValidityState { constructor() { throw new TypeError("Illegal constructor"); } } all({ ValidityState });
for (const k of STATES) get(ValidityState.prototype, k, function () { return states(this["\x01n"])[k]; });
const unfit = l => l.filter(n => n.willValidate && !n.validity.valid), warn = l => l.filter(n => fire(n, "invalid", "Event", { cancelable: true }));   // -> those whose invalid nobody prevented
const report1 = l => { const b = unfit(l), t = warn(b); if (t.length) focus(t[0]); return !b.length; };
const valid = { get validity() { const v = O.create(ValidityState.prototype); set(v, "\x01n", this); return v; }, get validationMessage() { return message(this); }, get willValidate() { return checks(this); }, setCustomValidity(s) { set(this, VAL + "e", String(s)); touched(); },
  checkValidity() { const b = unfit([this]); warn(b); return !b.length; }, reportValidity() { return report1([this]); },
  get form() { return formOf(this); }, get labels() { return fixed([...this.id ? found(doc, 'label[for="' + CSS.escape(this.id) + '"]', true) : [], ...this.closest("label") ? [this.closest("label")] : []]); } };
for (const k of ["Input", "Select", "TextArea", "Button", "FieldSet"]) gets(P("HTML" + k + "Element"), valid);
gets(P("HTMLFieldSetElement"), { get name() { return $.attr(this, "name") || ""; }, set name(v) { setAttr(this, "name", v); }, get elements() { return kept(this, KIDS + "f", () => live(() => found(this, "button,fieldset,input,object,output,select,textarea", true), HTMLCollection)); }, get type() { return "fieldset"; } });
// --- what a field has and shows ---
const caret = n => { const end = n[VAL] === undefined ? 0 : n.value.length; return [n[VAL + "s"] ?? end, n[VAL + "f"] ?? end]; };
const noPick = n => { if (!selects(n)) fail("InvalidStateError", "The input element's type ('" + typeOf(n) + "') does not support selection."); };
const picks = { get selectionStart() { return selects(this) ? caret(this)[0] : null; }, set selectionStart(i) { noPick(this); set(this, VAL + "s", i); }, get selectionEnd() { return selects(this) ? caret(this)[1] : null; }, set selectionEnd(i) { noPick(this); set(this, VAL + "f", i); },
  get selectionDirection() { return selects(this) ? "none" : null; }, setSelectionRange(a, b) { noPick(this); set(this, VAL + "s", a); set(this, VAL + "f", b); }, select() { if (selects(this)) this.setSelectionRange(0, this.value.length); },
  setRangeText(s, a = this.selectionStart, b = this.selectionEnd) { noPick(this); const v = this.value; this.value = v.slice(0, a) + s + v.slice(b); } };
gets(P("HTMLInputElement"), picks); gets(P("HTMLTextAreaElement"), picks);
const setValue = (n, s) => { touched(); set(n, VAL, s); n[VAL + "s"] = n[VAL + "f"] = undefined; $.show(n, n.localName === "input" && n.type === "password" ? "*".repeat(Math.min(255, s.length)) : s); };
const noNumber = n => { if (!kindOf(n)) fail("InvalidStateError", "This input element does not accept a number."); }, noDate = n => { if (!kindOf(n) || !words("date month week time").includes(typeOf(n))) fail("InvalidStateError", "This input element does not support Date values."); };
gets(P("HTMLInputElement"), { get type() { const t = low($.attr(this, "type") || "text"); return TYPES.includes(t) ? t : "text"; }, set type(v) { setAttr(this, "type", v); },
  get value() { if (valueMode(this)) return clean(this, this[VAL] ?? $.attr(this, "value") ?? ""); return $.attr(this, "value") ?? (isBox(this) ? "on" : ""); },
  set value(v) { v = v === null ? "" : String(v); if (typeOf(this) === "file") { if (v) fail("InvalidStateError", "This input element accepts a filename, which may only be programmatically set to the empty string."); } else if (valueMode(this)) setValue(this, clean(this, v)); else setAttr(this, "value", v); },
  get checked() { return this[CHECK] ?? $.attr(this, "checked") !== null; }, set checked(v) { check1(this, !!v); },
  get valueAsNumber() { const k = kindOf(this); return k ? k.read(this.value) : NaN; }, set valueAsNumber(v) { noNumber(this); v = +v; this.value = v === v ? kindOf(this).write(v) : ""; },
  get valueAsDate() { if (!kindOf(this) || !words("date month week time").includes(typeOf(this))) return null; const x = this.valueAsNumber; if (x !== x) return null; return new Date(typeOf(this) === "month" ? utc(1970 + Math.floor(x / 12), x % 12, 1) : x); },
  set valueAsDate(d) { noDate(this); if (d !== null && !(d instanceof Date)) throw new TypeError("Failed to set the 'valueAsDate' property on 'HTMLInputElement': The provided value is not a Date."); const t = d === null ? NaN : d.getTime(); this.value = t === t ? typeOf(this) === "month" ? kindOf(this).write((d.getUTCFullYear() - 1970) * 12 + d.getUTCMonth()) : kindOf(this).write(t) : ""; },
  get files() { return typeOf(this) === "file" ? [] : null; }, get indeterminate() { return false; }, set indeterminate(v) {}, showPicker() {},
  stepUp(k = 1) { const kind = kindOf(this), st = kind && stepOf(this); if (!st) fail("InvalidStateError", "This form element does not have an allowed value step."); const [lo, hi] = bounds(this), b = baseOf(this); let x = kind.read(this.value); if (x !== x) x = 0;
    x = b + Math.round((x - b) / st) * st + k * st; if (x < lo) x = lo; if (x > hi) x = hi; this.value = typeOf(this) === "number" || typeOf(this) === "range" ? String(fit(x)) : kind.write(x); }, stepDown(k = 1) { this.stepUp(-k); },
  get formAction() { const a = $.attr(this, "formaction"); return a === null || a === "" ? here : absolute(a) || a; }, set formAction(v) { setAttr(this, "formaction", v); } });
gets(P("HTMLTextAreaElement"), { get type() { return "textarea"; }, get value() { return this[VAL] ?? this.textContent; }, set value(v) { setValue(this, v === null ? "" : String(v)); }, get defaultValue() { return this.textContent; }, set defaultValue(v) { this.textContent = v; }, get textLength() { return this.value.length; } });
gets(P("HTMLButtonElement"), { get type() { const t = low($.attr(this, "type")); return t === "button" || t === "reset" ? t : "submit"; }, set type(v) { setAttr(this, "type", v); },
  get formAction() { const a = $.attr(this, "formaction"); return a === null || a === "" ? here : absolute(a) || a; }, set formAction(v) { setAttr(this, "formaction", v); } });
for (const K of ["HTMLInputElement", "HTMLButtonElement"]) gets(P(K), { get formMethod() { const m = $.attr(this, "formmethod"); return m === null ? "" : oneOf(m, "get post dialog"); }, set formMethod(v) { setAttr(this, "formmethod", v); },
  get formEnctype() { const m = $.attr(this, "formenctype"); return m === null ? "" : oneOf(m, ENCODINGS); }, set formEnctype(v) { setAttr(this, "formenctype", v); },
  get formNoValidate() { return $.attr(this, "formnovalidate") !== null; }, set formNoValidate(v) { v ? setAttr(this, "formnovalidate", "") : noAttr(this, "formnovalidate"); },
  get formTarget() { return $.attr(this, "formtarget") || ""; }, set formTarget(v) { setAttr(this, "formtarget", v); } });
const ENCODINGS = "application/x-www-form-urlencoded multipart/form-data text/plain", oneOf = (v, list) => { v = low(v); return words(list).includes(v) ? v : words(list)[0]; };
const optionsOf = n => found(n, "option", true), selectOf = o => o.closest("select");
gets(P("HTMLSelectElement"), { get type() { return this.multiple ? "select-multiple" : "select-one"; }, get options() { return kept(this, KIDS + "o", () => live(() => optionsOf(this))); }, get length() { return optionsOf(this).length; },
  get selectedIndex() { const l = optionsOf(this); let i = l.findIndex(o => o[CHECK]); if (i < 0 && !l.some(o => o[CHECK] !== undefined)) { for (let k = l.length; k-- && i < 0;) if (l[k].defaultSelected) i = k; if (i < 0 && !this.multiple && l.length) i = Math.max(0, l.findIndex(o => !o.disabled)); } return i; },
  set selectedIndex(i) { const l = optionsOf(this); l.forEach((o, k) => set(o, CHECK, k === i)); $.show(this, l[i] ? l[i].text : ""); }, get selectedOptions() { const i = this.selectedIndex; return optionsOf(this).filter((o, k) => this.multiple ? o[CHECK] ?? o.defaultSelected : k === i); },
  get value() { const o = optionsOf(this)[this.selectedIndex]; return o ? o.value : ""; }, set value(v) { v = String(v); this.selectedIndex = optionsOf(this).findIndex(o => o.value === v); }, add(o, before = null) { put(this, o, typeof before === "number" ? optionsOf(this)[before] || null : before); }, item(i) { return optionsOf(this)[i] || null; }, [Symbol.iterator]() { return optionsOf(this)[Symbol.iterator](); } });
gets(P("HTMLOptionElement"), { get text() { return words(this.textContent).join(" "); }, set text(s) { this.textContent = s; }, get value() { return $.attr(this, "value") ?? this.text; }, set value(v) { setAttr(this, "value", v); }, get label() { return $.attr(this, "label") ?? this.text; }, get index() { const s = selectOf(this); return s ? optionsOf(s).indexOf(this) : 0; }, get form() { return formOf(this); },
  get selected() { const s = selectOf(this); return s ? s.multiple ? this[CHECK] ?? this.defaultSelected : optionsOf(s)[s.selectedIndex] === this : !!this[CHECK]; }, set selected(v) { const s = selectOf(this); if (s && !s.multiple) s.selectedIndex = v ? this.index : 0; else set(this, CHECK, !!v); } });
const check1 = (n, v) => { if (v && typeOf(n) === "radio" && n.name) for (const o of found(formOf(n) || n.getRootNode(), 'input[type=radio][name="' + CSS.escape(n.name) + '"]', true)) if (o !== n && o.checked) { set(o, CHECK, false); $.check(o, false); } set(n, CHECK, v); $.check(n, v); touched(); };
class HTMLFormControlsCollection extends HTMLCollection { namedItem(k) { const l = []; for (let i = 0; i < this.length; i++) if (this[i].id === k || this[i].getAttribute("name") === k) l.push(this[i]); return l.length > 1 ? O.setPrototypeOf(l, RadioNodeList.prototype) : l[0] || null; } }
class RadioNodeList extends NodeList { get value() { const c = [...this].find(n => isBox(n) && typeOf(n) === "radio" && n.checked); return c ? c.value : ""; } set value(v) { const c = [...this].find(n => isBox(n) && typeOf(n) === "radio" && n.value === String(v)); if (c) c.checked = true; } }
all({ HTMLFormControlsCollection, RadioNodeList });
gets(P("HTMLFormElement"), { get elements() { return kept(this, KIDS + "f", () => live(() => fields(this), HTMLFormControlsCollection)); }, get length() { return fields(this).length; }, get action() { return absolute($.attr(this, "action") || "") || here; }, set action(v) { setAttr(this, "action", v); },
  get method() { return oneOf($.attr(this, "method") || "", "get post dialog"); }, set method(v) { setAttr(this, "method", v); }, get enctype() { return oneOf($.attr(this, "enctype") || "", ENCODINGS); }, set enctype(v) { setAttr(this, "enctype", v); }, get encoding() { return this.enctype; }, set encoding(v) { setAttr(this, "enctype", v); },
  submit() { submitForm(this, null, true); }, requestSubmit(by = null) { if (by !== null && by !== undefined) { if (!isSubmit(by)) throw new TypeError("Failed to execute 'requestSubmit' on 'HTMLFormElement': The specified element is not a submit button."); if (formOf(by) !== this) fail("NotFoundError", "Failed to execute 'requestSubmit' on 'HTMLFormElement': The specified element is not owned by this form element."); } submitForm(this, by || null, false); },
  checkValidity() { const b = unfit(fields(this)); warn(b); return !b.length; }, reportValidity() { return report1(fields(this)); },
  reset() { if (!fire(this, "reset", "Event", { bubbles: true, cancelable: true })) return; touched(); for (const n of fields(this)) { delete n[VAL + "u"]; if (isBox(n)) { delete n[CHECK]; $.check(n, n.checked); } else if (n.localName === "select") { for (const o of optionsOf(n)) delete o[CHECK]; $.show(n, optionsOf(n)[n.selectedIndex]?.text || ""); } else if (n[VAL] !== undefined) { delete n[VAL]; setValue(n, n.value); delete n[VAL]; } } },
  [Symbol.iterator]() { return fields(this)[Symbol.iterator](); } });
// --- what a form sends: its entries, then a body ---
const building = new WeakSet(), sending = new WeakSet();
const entries = (form, by) => { // -> [[name, text or File]], or null while it is being built already
  if (building.has(form)) return null; building.add(form); try { const l = [], add = (k, v) => l.push([k, v]);
    for (const n of found(form.getRootNode().nodeType === 9 ? doc : form, "button,input,select,textarea", true)) { if (formOf(n) !== form || n.closest("datalist") || off(n)) continue; const t = typeOf(n), k = n.name;
      if (n.localName === "button" || words("submit image reset button").includes(t)) { if (n !== by) continue; if (t === "image") { const p = k ? k + "." : ""; add(p + "x", "0"); add(p + "y", "0"); continue; } }
      if (!k || isBox(n) && !n.checked) continue;
      if (n.localName === "select") { for (const o of n.selectedOptions) if (!o.disabled) add(k, o.value); }
      else if (t === "file") add(k, new File([], "", { type: "application/octet-stream" }));
      else if (t === "hidden" && low(k) === "_charset_") add(k, "UTF-8"); else add(k, n.value);
      const dir = $.attr(n, "dirname"); if (dir && (n.localName === "textarea" || t === "text" || t === "search")) add(dir, "ltr"); }
    const fd = new FormData(); fd["\x01l"] = l; if (G.FormDataEvent) { const ev = new G.FormDataEvent("formdata", { bubbles: true, formData: fd }); ev.isTrusted = true; dispatch(form, ev); } return fd["\x01l"];
  } finally { building.delete(form); } };
const crlf = s => s.replace(/\r\n|\r|\n/g, "\r\n"), plainOf = l => l.map(([k, v]) => [crlf(k), typeof v === "string" ? crlf(v) : v.name]);
const quoted = s => $.toUtf8(crlf(s)).replace(/"/g, "%22").replace(/\r/g, "%0D").replace(/\n/g, "%0A");
const multipart = l => { const line = "----forth" + $.random() + $.random() + Date.now() % 1e6; let s = "";
  for (const [k, v] of l) s += "--" + line + "\r\nContent-Disposition: form-data; name=\"" + quoted(k) + "\"" + (typeof v === "string" ? "\r\n\r\n" + $.toUtf8(crlf(v)) : "; filename=\"" + quoted(v.name) + "\"\r\nContent-Type: " + (v.type || "application/octet-stream") + "\r\n\r\n" + v["\x01b"]) + "\r\n";
  return [s + "--" + line + "--\r\n", "multipart/form-data; boundary=" + line]; };
const submitForm = (form, by, plain) => { // plain: form.submit(), without checks and the submit event
  if (!form.isConnected) return;
  if (!plain) { if (sending.has(form)) return; if (!form.noValidate && !(by && by.formNoValidate) && !report1(fields(form))) return;
    sending.add(form); let go; try { go = fire(form, "submit", "SubmitEvent", { bubbles: true, cancelable: true, submitter: by }); } finally { sending.delete(form); } if (!go || !form.isConnected) return; }
  const pick = k => (by && $.attr(by, "form" + k) !== null ? $.attr(by, "form" + k) : $.attr(form, k)) || "", method = oneOf(pick("method"), "get post dialog"), type = oneOf(pick("enctype"), ENCODINGS);
  if (method === "dialog") { const d = form.closest("dialog"); if (d) d.close(by ? by.value : undefined); return; }
  const l = entries(form, by); if (!l) return; const u = new URL(by && $.attr(by, "formaction") ? by.formAction : form.action), p = u.protocol;
  if (p === "javascript:") return follow(u.href);
  if (method === "get" || !(p === "http:" || p === "https:")) { if (method === "get" && /^(https?|ftp|data|file):$/.test(p)) { const h = u.hash; u.hash = ""; u.search = ""; return follow(u.href + "?" + new URLSearchParams(plainOf(l)).toString() + h); } return follow(u.href); }
  const [body, kind] = type === "multipart/form-data" ? multipart(l) : type === "text/plain" ? [$.toUtf8(plainOf(l).map(([k, v]) => k + "=" + v + "\r\n").join("")), "text/plain"] : [new URLSearchParams(plainOf(l)).toString(), type];
  if ($.urlPost && type === "application/x-www-form-urlencoded") return void $.urlPost(u.href, body);
  if (!$.post) return void $.log(1, "This form cannot be submitted here"); $.post(u.href, 0, body, kind); };
class FormData { constructor(form, by) { set(this, "\x01l", []); if (form === undefined) return; if (!(form instanceof G.HTMLFormElement)) throw new TypeError("Failed to construct 'FormData': parameter 1 is not of type 'HTMLFormElement'.");
    if (by !== undefined && by !== null) { if (!isSubmit(by)) throw new TypeError("Failed to construct 'FormData': The specified element is not a submit button."); if (formOf(by) !== form) fail("NotFoundError", "Failed to construct 'FormData': The specified element is not owned by this form element."); }
    const l = entries(form, by); if (!l) fail("InvalidStateError", "Failed to construct 'FormData': The form is already being built."); this["\x01l"] = l; }
  append(k, v) { this["\x01l"].push([String(k), v instanceof Blob ? v : String(v)]); } delete(k) { this["\x01l"] = this["\x01l"].filter(p => p[0] !== k); } get(k) { const p = this["\x01l"].find(p => p[0] === k); return p ? p[1] : null; } getAll(k) { return this["\x01l"].filter(p => p[0] === k).map(p => p[1]); } has(k) { return this["\x01l"].some(p => p[0] === k); }
  set(k, v) { const i = this["\x01l"].findIndex(p => p[0] === k); if (i < 0) this.append(k, v); else { this["\x01l"][i][1] = String(v); this["\x01l"] = this["\x01l"].filter((p, j) => j <= i || p[0] !== k); } } forEach(f, me) { for (const [k, v] of this["\x01l"]) f.call(me, v, k, this); } entries() { return this["\x01l"].map(p => [...p])[Symbol.iterator](); } keys() { return this["\x01l"].map(p => p[0])[Symbol.iterator](); } values() { return this["\x01l"].map(p => p[1])[Symbol.iterator](); } [Symbol.iterator]() { return this.entries(); } }

// --- focus, taps and keys ---
let focused = null;
const canFocus = n => ["input", "select", "textarea", "button"].includes(n.localName) ? !n.disabled && typeOf(n) !== "hidden" : n.localName === "a" ? $.attr(n, "href") !== null : $.attr(n, "tabindex") !== null || n.isContentEditable;
const focus = n => { if (n && (!canFocus(n) || !n.isConnected)) return; const was = focused; if (n === was) return; if (was) { focused = null; changed(was); fire(was, "blur", "FocusEvent", { relatedTarget: n }); fire(was, "focusout", "FocusEvent", { bubbles: true, relatedTarget: n }); }
  focused = n; $.focus(n, !!n && isText(n) && !n.readOnly); if (n) { set(n, VAL + "w", isText(n) ? n.value : undefined); fire(n, "focus", "FocusEvent", { relatedTarget: was }); fire(n, "focusin", "FocusEvent", { bubbles: true, relatedTarget: was }); } };
const changed = n => { if (isText(n) && n[VAL + "w"] !== undefined && n[VAL + "w"] !== n.value) { set(n, VAL + "w", n.value); fire(n, "change", "Event", { bubbles: true }); } };
const both = n => { fire(n, "input", "Event", { bubbles: true, composed: true }); fire(n, "change", "Event", { bubbles: true }); };
const clickOn = (n, trusted, init) => { // with what a click does of itself
  const box = n.closest?.("input"), isIt = box && isBox(box) && !box.disabled, was = isIt && box.checked, other = isIt && typeOf(box) === "radio" && box.name ? found(formOf(box) || doc, 'input[type=radio][name="' + CSS.escape(box.name) + '"]', true).find(o => o.checked) : null;
  if (isIt) check1(box, typeOf(box) === "radio" || !was);
  const ev = new G.PointerEvent("click", { bubbles: true, cancelable: true, composed: true, view: G, detail: trusted ? 1 : 0, pointerId: trusted ? 1 : -1, pointerType: trusted ? "touch" : "", ...init }); ev.isTrusted = trusted;
  const go = dispatch(n, ev);
  if (isIt) { if (!go) { check1(box, was); if (other) check1(other, true); } else if (box.checked !== was && box.isConnected) both(box); return go; }
  if (!go) return false;
  for (let e = n.nodeType === 1 ? n : n.parentElement; e; e = e.parentElement) { const k = e.localName;
    if (k === "a" && $.attr(e, "href") !== null) { follow(e.href); break; } if ((k === "button" || k === "input") && e.disabled) break;
    if (k === "button" || k === "input" && ["submit", "image", "reset", "button"].includes(typeOf(e))) { const f = formOf(e), t = typeOf(e); if (f && t !== "button") t === "reset" ? f.reset() : submitForm(f, e, false); break; }
    if (k === "video" && e.controls && trusted) { e.paused ? e.play().catch(() => {}) : e.pause(); break; }
    if (k === "input" || k === "textarea") break;
    if (k === "select" && trusted && !e.disabled) { const l = optionsOf(e); if (l.length > 1) { let i = e.selectedIndex; do i = (i + 1) % l.length; while (l[i].disabled && i !== e.selectedIndex); e.selectedIndex = i; both(e); } break; }
    if (k === "label") { const c = e.control; if (c && !c.contains(n) && !c.disabled) { if (trusted) focus(c); clickOn(c, trusted); } break; }
    if (k === "summary" && e.parentElement?.localName === "details") { e.parentElement.open = !e.parentElement.open; soon(() => fire(e.parentElement, "toggle")); break; } }
  return true; };
const down = new Map();                                                  // fingers
const touchOf = (id, t) => new Touch({ identifier: id, target: t.target, clientX: t.x, clientY: t.y, screenX: t.x, screenY: t.y, pageX: t.x, pageY: t.y + G.scrollY });
// A canvas that listens to the finger keeps it, as if its touch-action were none: a game or a cube to turn, not the page to scroll
const GRABBY = ["pointerdown", "pointermove", "touchstart", "touchmove", "mousedown", "mousemove"];
const grabs = n => n?.localName === "canvas" && GRABBY.some(k => (n[LIST]?.[k] || []).some(l => !l.gone && !l.quiet) || $.attr(n, "on" + k) !== null);
const pointer = (kind, x, y, id) => { // 1 comes down, 2 moves, 3 goes up, 4 the page scrolls instead. -> 1: a script keeps it for itself
  let t = down.get(id);
  if (kind === 1) { down.set(id, t = { target: $.at(x, y) || doc.documentElement, x, y, kept: false, captured: null }); if (t.target.nodeType !== 1) t.target = t.target.parentElement; t.grab = grabs(t.target); }
  if (!t) return 0; const moved = [x - t.x, y - t.y]; t.x = x; t.y = y; if (kind > 2) down.delete(id);
  const mouse = { bubbles: true, cancelable: true, composed: true, view: G, clientX: x, clientY: y, screenX: x, screenY: y }, over = t.captured || t.target;
  const p = (type, more) => fire(over, type, "PointerEvent", { ...mouse, pointerId: id + 2, pointerType: "touch", isPrimary: id === 0, width: 20, height: 20, pressure: kind < 3 ? 0.5 : 0, movementX: moved[0], movementY: moved[1], button: kind === 2 ? -1 : 0, buttons: kind < 3 ? 1 : 0, ...more });
  if (kind === 1) { p("pointerover"); p("pointerenter", { bubbles: false }); } p(["", "pointerdown", "pointermove", "pointerup", "pointercancel"][kind]); if (kind > 2) { p("pointerout"); p("pointerleave", { bubbles: false }); }
  const mine = touchOf(id, t), touches = [...down].map(([i, t]) => touchOf(i, t));
  if (!fire(t.target, ["", "touchstart", "touchmove", "touchend", "touchcancel"][kind], "TouchEvent", { bubbles: true, cancelable: kind < 4, composed: true, view: G, touches, targetTouches: touches.filter(o => o.target === t.target), changedTouches: [mine] })) t.kept = true;
  return t.kept || kind < 3 && (t.grab || $.seen(t.target, "touch-action") === "none") ? 1 : 0; };
const AROUND = [0, 0, 0, -4, 0, 4, -4, 0, 4, 0, 0, -8, 0, 8, -8, 0, 8, 0, -8, -8, 8, -8, -8, 8, 8, 8];
const minds = n => { for (; n && n !== doc.body && n !== doc; n = n.parentNode) if (n.nodeType === 1 && (canFocus(n) || n.localName === "label" || n.localName === "summary" || n[LIST]?.click || $.attr(n, "onclick") !== null)) return true; return false; };
const near = (x, y) => { let first = null; for (let i = 0; i < AROUND.length; i += 2) { const n = $.at(x + AROUND[i], y + AROUND[i + 1]); if (!i) first = n; if (n && minds(n)) return n; } return first; };
const tap = (x, y) => { // after a finger that nobody kept -> 1: something was there
  const n = near(x, y) || doc.documentElement, e = n.nodeType === 1 ? n : n.parentElement, mouse = { bubbles: true, cancelable: true, composed: true, view: G, detail: 1, clientX: x, clientY: y, screenX: x, screenY: y };
  fire(e, "mousemove", "MouseEvent", mouse); if (fire(e, "mousedown", "MouseEvent", { ...mouse, buttons: 1 })) { let f = e; while (f && !canFocus(f)) f = f.parentElement; if (f && f === focused) $.focus(f, isText(f) && !f.readOnly); else focus(f); if (f && isText(f)) { const z = f.value.length; set(f, VAL + "s", z); set(f, VAL + "f", z); } } fire(e, "mouseup", "MouseEvent", mouse);
  clickOn(e, true, { clientX: x, clientY: y, screenX: x, screenY: y }); return 1; };
const CODES = { Enter: 13, Backspace: 8, Tab: 9, Escape: 27, " ": 32, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, PageUp: 33, PageDown: 34, End: 35, Home: 36, Delete: 46 };
const keyOn = key => { // pressed and let go; into the field that has the focus -> 1: a script took it
  const n = focused || doc.body || doc.documentElement, one = key.length === 1, up = one ? key.toUpperCase() : key, code = !one ? key : up >= "A" && up <= "Z" ? "Key" + up : key >= "0" && key <= "9" ? "Digit" + key : key === " " ? "Space" : "", keyCode = CODES[key] || (one ? up.charCodeAt(0) : 0);
  const init = { bubbles: true, cancelable: true, composed: true, view: G, key, code, keyCode, which: keyCode, shiftKey: one && key !== key.toLowerCase() }; let go = fire(n, "keydown", "KeyboardEvent", init);
  if (go && (one || key === "Enter")) go = fire(n, "keypress", "KeyboardEvent", { ...init, charCode: one ? key.charCodeAt(0) : 13, keyCode: one ? key.charCodeAt(0) : 13, which: one ? key.charCodeAt(0) : 13 });
  const e = focused; let used = !go; if (go && e && isText(e) && !e.readOnly && !e.disabled) { used = true; const area = e.localName === "textarea";
    if (one || key === "Enter" && area) { const c = one ? key : "\n"; if ((e.maxLength < 0 || e.value.length < e.maxLength)) edit(e, c, one ? "insertText" : "insertLineBreak"); } else if (key === "Backspace") { if (e.value) edit(e, "", "deleteContentBackward"); } else if (key === "Enter") { changed(e); const f = formOf(e); if (f && e.localName === "input") implicit(f); } else if (key === "Escape") { focus(null); } else used = false; }
  else if (go && e && (key === "Enter" || key === " ") && ["button", "a", "summary"].includes(e.localName)) { used = true; clickOn(e, true); } else if (go && e && key === " " && isBox(e)) { used = true; clickOn(e, true); }
  fire(focused || n, "keyup", "KeyboardEvent", init); return used ? 1 : 0; };
const implicit = f => { // Enter in a field: its form's first submit button is clicked; without one the form is sent if this is its only field of text
  const l = fields(f), b = l.find(isSubmit); if (b) { if (!off(b)) clickOn(b, true, { detail: 0 }); return; }
  if (l.filter(n => n.localName === "input" && words("text search url tel email password date month week time datetime-local number").includes(typeOf(n))).length < 2) submitForm(f, null, false); };
const edit = (e, s, inputType) => { const data = inputType === "insertText" ? s : null; if (!fire(e, "beforeinput", "InputEvent", { bubbles: true, cancelable: true, data, inputType })) return; set(e, VAL + "u", true); const v = e.value, [a, b] = caret(e); if (inputType[0] === "d") { const from = a === b ? Math.max(0, a - 1) : a; setValue(e, v.slice(0, from) + v.slice(b)); if (b < v.length) e.setSelectionRange(from, from); }
  else { setValue(e, v.slice(0, a) + s + v.slice(b)); if (b < v.length) e.setSelectionRange(a + s.length, a + s.length); } fire(e, "input", "InputEvent", { bubbles: true, composed: true, data, inputType }); };

// --- time ---
let timers = [], last = 0, nested = 0, frames = [], drawing = [], drawIndex = 0, drawAt = 0, lastFrame = 0;
const wake = () => $.wake(timers.length ? timers[0].at : -1);
const later = t => { let i = timers.length; while (i && timers[i - 1].at > t.at) i--; timers.splice(i, 0, t); };
const timer = (f, ms, args, every) => { ms = Math.min(Math.max(0, Math.trunc(+ms) || 0), 2147483647); if (nested > 4) ms = Math.max(4, ms); if (every) ms = Math.max(1, ms); const id = ++last; later({ id, f, args, at: $.now() + ms, every: every ? ms : -1, deep: nested + 1 }); wake(); return id; };
const stopTimer = id => { const i = timers.findIndex(t => t.id === id); if (i >= 0) { timers.splice(i, 1); wake(); } };
const ring = () => { // one timer that is due
  const t = timers[0]; if (!t || t.at > $.now()) return wake(); timers.shift(); nested = t.deep; if (t.every >= 0) { t.deep++; t.at = Math.max($.now(), t.at + (nested > 4 ? Math.max(4, t.every) : t.every)); later(t); }
  try { typeof t.f === "function" ? t.f.apply(G, t.args) : $.eval(String(t.f)); } catch (e) { report(e); } finally { nested = 0; wake(); } };
const draw = () => { // the host drains microtasks after each callback
  if (!drawing.length) { drawAt = $.now(); drawing = frames; frames = []; drawIndex = 0; $.frame(0); }
  while (drawIndex < drawing.length) {
    const f = drawing[drawIndex++];
    if (f.canceled) continue;
    try { f.f(drawAt); } catch (e) { report(e); }
    break;
  }
  if (drawIndex < drawing.length) return true;
  drawing = [];
  return false;
};
const soon = f => timer(f, 0, NONE);
const queueMicrotask = f => { if (typeof f !== "function") throw new TypeError("queueMicrotask needs a function"); Promise.resolve().then(() => { try { f(); } catch (e) { report(e); } }); };
all({ setTimeout: (f, ms, ...args) => timer(f, ms, args), setInterval: (f, ms, ...args) => timer(f, ms, args, true), clearTimeout: stopTimer, clearInterval: stopTimer, queueMicrotask,
  requestAnimationFrame(f) { if (typeof f !== "function") throw new TypeError("requestAnimationFrame needs a function"); frames.push({ f, id: ++lastFrame }); $.frame(1); return lastFrame; }, cancelAnimationFrame(id) { const active = drawing.find(f => f.id === id); if (active) active.canceled = true; frames = frames.filter(f => f.id !== id); if (!frames.length) $.frame(0); },
  requestIdleCallback: f => timer(() => f({ didTimeout: false, timeRemaining: () => 10 }), 1, NONE), cancelIdleCallback: stopTimer });
const began = $.now(), marks = [], performance = new EventTarget(); // of dom.fth: ms since the page came
O.assign(performance, { timeOrigin: Date.now() - began, navigation: { type: 0 }, timing: { navigationStart: Date.now() - began }, now: () => $.now(), mark(name) { const m = { name, entryType: "mark", startTime: $.now(), duration: 0 }; marks.push(m); return m; }, measure(name, a, b) { const t = n => marks.findLast?.(m => m.name === n)?.startTime ?? 0, m = { name, entryType: "measure", startTime: t(a), duration: (b ? t(b) : $.now()) - t(a) }; marks.push(m); return m; },
  getEntries: () => [...marks], getEntriesByType: t => marks.filter(m => m.entryType === t), getEntriesByName: n => marks.filter(m => m.name === n), clearMarks() { marks.length = 0; }, clearMeasures() {} }); set(G, "performance", performance);

// --- scripts of the page, in their order ---
const fresh = new Set(), waiting = [];                                   // made by a script and not run yet; those still to run
let running = null, state = "loading", told2 = false, pending = 0;
const isJs = n => { let t = $.attr(n, "type"); if (t === null) { t = $.attr(n, "language"); t = t ? "text/" + t : ""; } t = low(t).trim(); return !t || ["text/javascript", "application/javascript", "application/x-javascript", "text/ecmascript", "application/ecmascript", "text/jscript"].includes(t) || t.startsWith("text/javascript1."); };
// The test host may observe script lifecycle and queue sizes, without inspecting script text.
const scriptTrace = $.scriptTrace && ((what, n) => $.scriptTrace(what, n ? $.attr(n, "src") === null ? 0 : 1 : -1, waiting.length, deferred.length, pending));
const runScript = (n, s) => { const was = running; running = n; scriptTrace?.("begin", n); try { $.eval(s, n); scriptTrace?.("returned", n); } catch (e) { scriptTrace?.("exception", n); report(e); } finally { running = was; } };
const loadThen = (n, f) => { pending++; scriptTrace?.("fetch", n); const own = absolute($.attr(n, "src")) || ""; if (own.startsWith("data:") || own.startsWith("blob:")) { const r = inline(own); soon(() => { pending--; f(r ? { ...r, ok: true, text: () => $.utf8(r.body) } : { ok: false, url: own }); step(); }); return; } ask("GET", absolute($.attr(n, "src")) || "", "", "", 2); answers.set(asked, r => { pending--; f(r); step(); }); };
const outcome = (n, r) => { if (r.nativeSheet) { fire(n, "error"); return; } if (r.ok) { runScript(n, r.text()); fire(n, "load"); } else { scriptTrace?.("missing", n); $.log(2, "A script did not come: " + r.url); fire(n, "error"); } };
const isMod = n => !!$.module && low($.attr(n, "type") || "").trim() === "module";       // modules of jsmods.fth, through domapi.fth
const isMap = n => !!$.importMap && low($.attr(n, "type") || "").trim() === "importmap";
const runMap = n => { if ($.attr(n, "src") !== null) return fire(n, "error"); try { $.importMap(n.textContent); } catch (e) { report(e); } };
const ready = n => { if (n[RAN] || !(isJs(n) || isMod(n) || isMap(n)) || n.localName !== "script") return false; if ($.module && !isMod(n) && !isMap(n) && $.attr(n, "nomodule") !== null) return false; if ($.attr(n, "src") === null && !n.textContent && !isMap(n)) return false; set(n, RAN, true); return true; };
const runModule = (n, then) => { // its imports come first; it is over when the whole graph has run. An inline one has the document base URL and its own record
  const src = $.attr(n, "src") !== null; pending++; scriptTrace?.("module-begin", n); let p; try { p = $.module(src ? undefined : n.textContent, src ? absolute($.attr(n, "src")) || "" : doc.baseURI); } catch (e) { p = Promise.reject(e); }
  Promise.resolve(p).then(() => { scriptTrace?.("module-returned", n); if (src) fire(n, "load"); }, e => { scriptTrace?.("module-exception", n); report(e); if (src) fire(n, "error"); }).finally(() => { pending--; then?.(); step(); }); };
const runFresh = () => { for (const n of [...fresh]) if (n.isConnected && ready(n)) { fresh.delete(n); if (isMap(n)) runMap(n); else if (isMod(n)) runModule(n); else if ($.attr(n, "src") === null) runScript(n, n.textContent); else if (n.async) loadThen(n, r => outcome(n, r)); else { inOrder.push({ n, r: null }); const mine = inOrder[inOrder.length - 1]; loadThen(n, r => { mine.r = r; while (inOrder.length && inOrder[0].r) { const x = inOrder.shift(); outcome(x.n, x.r); } }); } } };
const inOrder = [];
const deferred = [];
const start = () => { // all scripts that came with the page; those with nomodule too if there are no modules. A module waits as one with defer, unless async
  for (const n of found(doc, "script", true)) { if (!ready(n)) continue; const src = $.attr(n, "src") !== null, item = { n, src, r: null };
    if (isMap(n)) { runMap(n); continue; }
    if (isMod(n)) { if ($.attr(n, "async") !== null) runModule(n); else deferred.push({ n, mod: 1 }); continue; }
    // The native utility sheet already handled the CDN compiler. Keep other scripts in order.
    if (src && $.nativeUtilities() && (absolute($.attr(n, "src")) || "").split("?")[0].split("#")[0] === "https://cdn.tailwindcss.com/") {
      item.r = { nativeSheet: true }; ($.attr(n, "defer") !== null ? deferred : waiting).push(item); continue;
    }
    if (src) { const own = $.attr(n, "async") !== null; if (own) { loadThen(n, r => outcome(n, r)); continue; } loadThen(n, r => { item.r = r; }); } (src && $.attr(n, "defer") !== null ? deferred : waiting).push(item); }
  if ($.mediaLoad) for (const n of found(doc, "audio,video", true)) { preloadMedia(n); if (n.autoplay) n.play().catch(() => {}); }
  scriptTrace?.("queued"); step(); };
const step = () => $.step();                                             // dom.fth calls next soon
const next = () => { // runs one; each is a turn of its own, so that the page stays alive between them
  if (waiting.length && waiting[0].mod) { const w = waiting[0]; if (w.mod === 1) { w.mod = 2; runModule(w.n, () => { w.mod = 3; }); } if (w.mod !== 3) return; waiting.shift(); return step(); }
  if (waiting.length) { const w = waiting[0]; if (isMap(w.n)) { waiting.shift(); runMap(w.n); return step(); } if (w.src && !w.r) return; waiting.shift(); w.src ? outcome(w.n, w.r) : runScript(w.n, w.n.textContent); return step(); }
  if (state === "loading") { state = "interactive"; scriptTrace?.("interactive"); fire(doc, "readystatechange"); waiting.push(...deferred.splice(0)); return step(); }
  if (!told2) { told2 = true; scriptTrace?.("dom-content-loaded"); touched(); fire(doc, "DOMContentLoaded", "Event", { bubbles: true }); return step(); }
  if (state === "interactive" && !pending && !pictures) { state = "complete"; fire(doc, "readystatechange"); fire(G, "load", "Event", {}, doc); fire(G, "pageshow", "PageTransitionEvent"); if (location.hash) $.aim(location.hash.slice(1)); scriptTrace?.("complete"); } };
let pictures = 0;                                                        // that a script asked for with new Image or src=
const loadAttr = (n, name) => { if ($.mediaLoad && n instanceof G.HTMLMediaElement) { if (name === "src") { releaseMedia(n); preloadMedia(n); } else if (name === "loop") mediaCommand(n, 6, +n.loop); } if ((name === "width" || name === "height") && n.localName === "canvas") { for (const k in contexts) contexts[k](1, n); return; } if (name === "src" && n instanceof G.HTMLImageElement) { set(n, RAN, 1); const url = absolute($.attr(n, "src")); pictures++; ask("GET", url || "", "", "", 3); answers.set(asked, r => { pictures--; if (url !== absolute($.attr(n, "src"))) return step(); set(n, RAN, r.w ? { w: r.w, h: r.h } : 0); if (r.w && !n.isConnected) $.keepPicture?.(n); fire(n, r.w ? "load" : "error"); step(); }); } else if (name === "src" && fresh.has(n) && n.isConnected) runFresh(); };

// --- elements of the page's own making ---
const customs = new Map(), hopes = new Map(); let raising = null;
const upgrade = (n, C) => { raising = n; try { new C(); } catch (e) { report(e); } finally { raising = null; } set(n, "\x01own", C); for (const a of C["\x01watch"]) { const v = $.attr(n, a); if (v !== null) n.attributeChangedCallback?.(a, null, v); } };
const customOf = n => customs.get(n.localName + ($.attr(n, "is") ? "/" + $.attr(n, "is") : ""));
const each = (n, f) => { if (n.nodeType !== 1 && n.nodeType !== 11) return; if (n.nodeType === 1) f(n); for (const c of kids(n)) each(c, f); };
const upgradeAll = n => each(n, e => { const C = customOf(e); if (C && !e["\x01own"]) upgrade(e, C); });
const came = n => { if (n.isConnected) each(n, e => { const C = customOf(e); if (!C) return; if (!e["\x01own"]) upgrade(e, C); if (!e["\x01in"]) { set(e, "\x01in", true); try { e.connectedCallback?.(); } catch (x) { report(x); } } }); };
const lost = n => each(n, e => { if (e["\x01in"]) { set(e, "\x01in", false); try { e.disconnectedCallback?.(); } catch (x) { report(x); } } });
const attrChanged = (n, a, old, v) => { const C = n["\x01own"]; if (C && C["\x01watch"].includes(a)) try { n.attributeChangedCallback?.(a, old, v); } catch (e) { report(e); } };
const customElements = { define(name, C, o) { const key = o && o.extends ? o.extends + "/" + name : name; if (!name.includes("-")) fail("SyntaxError", "\"" + name + "\" is not a valid custom element name"); if (customs.has(key)) fail("NotSupportedError", "the name \"" + name + "\" has already been used with this registry"); set(C, "\x01watch", [...C.observedAttributes || NONE].map(low)); set(C, "\x01name", o && o.extends || name); customs.set(key, C); came(doc.documentElement); hopes.get(name)?.ok(C); },
  get(name) { return customs.get(name); }, whenDefined(name) { if (customs.has(name)) return Promise.resolve(customs.get(name)); if (!hopes.has(name)) { const h = {}; h.p = new Promise(ok => { h.ok = ok; }); hopes.set(name, h); } return hopes.get(name).p; }, upgrade: upgradeAll };
for (const k of HTMLS) { const p = P(k), made = { [k]: function () { if (!new.target || new.target === made) throw new TypeError("Illegal constructor"); if (!new.target["\x01name"]) throw new TypeError("Illegal constructor"); const n = raising || $.make(new.target["\x01name"], 0); raising = null; if (n["\x01own"] === undefined) set(n, "\x01own", new.target); return O.setPrototypeOf(n, new.target.prototype); } }[k];
  O.setPrototypeOf(made, k === "HTMLElement" ? G.Element : G.HTMLElement); O.defineProperty(made, "prototype", { value: p, writable: false }); set(p, "constructor", made); set(G, k, made); }
G.HTMLScriptElement.supports = t => t === "classic" || t === "module" && !!$.module || t === "importmap" && !!$.importMap;
const maker = (Kind, f) => { const C = { [Kind]: function (...a) { return f(...a); } }[Kind]; return C; };
set(G, "Text", O.assign(function Text(s = "") { return textNode(s); }, {})); G.Text.prototype = O.getPrototypeOf($.text("")); set(G, "Comment", function Comment(s = "") { return $.comment(String(s)); }); G.Comment.prototype = O.getPrototypeOf($.comment("")); set(G, "DocumentFragment", function DocumentFragment() { return $.fragment(); }); G.DocumentFragment.prototype = O.getPrototypeOf($.fragment());
set(G, "Image", function Image(w, h) { const n = make("img"); if (w !== undefined) n.width = w; if (h !== undefined) n.height = h; return n; }); G.Image.prototype = P("HTMLImageElement"); set(G, "Option", function Option(t, v, d, s) { const n = make("option"); if (t !== undefined) n.text = t; if (v !== undefined) n.value = v; if (s) n.selected = true; return n; }); G.Option.prototype = P("HTMLOptionElement"); set(G, "Audio", function Audio(src) { const n = make("audio"); if (src) n.src = src; return n; }); G.Audio.prototype = P("HTMLAudioElement");

// --- document ---
const make = (name, space = 0) => { name = String(name); const n = $.make(space ? name : name.toLowerCase(), space); if (!n) fail("InvalidCharacterError", "The tag name provided ('" + name + "') is not a valid name."); if (n.localName === "script") fresh.add(n); if (customs.size) { const C = customOf(n); if (C) upgrade(n, C); } return n; };
class Range { constructor() { this.startContainer = this.endContainer = this.commonAncestorContainer = doc; this.startOffset = this.endOffset = 0; this.collapsed = true; } setStart(n, i) { this.startContainer = this.commonAncestorContainer = n; this.startOffset = i; } setEnd(n, i) { this.endContainer = n; this.endOffset = i; } selectNode(n) { this.setStart(n, 0); this.setEnd(n, 1); this.collapsed = false; } selectNodeContents(n) { this.selectNode(n); }
  setStartBefore(n) { this.setStart(n, 0); } setEndAfter(n) { this.setEnd(n, 1); } collapse() { this.collapsed = true; } cloneRange() { return O.assign(new Range(), this); } detach() {} toString() { return this.collapsed ? "" : this.startContainer.textContent; } createContextualFragment(s) { const n = this.startContainer; return inside(n.nodeType === 1 ? n : doc.body, s); } deleteContents() {} insertNode(n) { put(this.startContainer, n, this.startContainer.childNodes[this.startOffset] || null); }
  getBoundingClientRect() { const n = this.startContainer, e = n.nodeType === 1 ? n : n.parentElement; return e ? e.getBoundingClientRect() : new DOMRect(); } getClientRects() { return [this.getBoundingClientRect()]; } }
const selection = { rangeCount: 0, isCollapsed: true, type: "None", anchorNode: null, focusNode: null, anchorOffset: 0, focusOffset: 0, removeAllRanges() {}, addRange() {}, getRangeAt() { fail("IndexSizeError", "0 is not a valid index."); }, collapse() {}, empty() {}, selectAllChildren() {}, toString: () => "" };
class TreeWalker { constructor(root, what, f) { this.root = this.currentNode = root; this.whatToShow = what; this.filter = f || null; } accept(n) { if (!(this.whatToShow >>> n.nodeType - 1 & 1)) return 3; const f = this.filter; return f ? (typeof f === "function" ? f(n) : f.acceptNode(n)) : 1; }
  nextNode() { let n = this.currentNode, r = 1; for (;;) { let m = r === 2 ? null : n.firstChild; while (!m) { if (n === this.root) return null; m = n.nextSibling; if (!m) { n = n.parentNode; if (!n) return null; } } n = m; r = this.accept(n); if (r === 1) return this.currentNode = n; } }
  parentNode() { let n = this.currentNode; while (n !== this.root && (n = n.parentNode)) if (this.accept(n) === 1) return this.currentNode = n; return null; } firstChild() { for (let n = this.currentNode.firstChild; n; n = n.nextSibling) if (this.accept(n) === 1) return this.currentNode = n; return null; } nextSibling() { for (let n = this.currentNode.nextSibling; n; n = n.nextSibling) if (this.accept(n) === 1) return this.currentNode = n; return null; } [Symbol.iterator]() { return { next: () => { const value = this.nextNode(); return { value, done: !value }; } }; } }
const NodeFilter = { FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3, SHOW_ALL: 0xFFFFFFFF, SHOW_ELEMENT: 1, SHOW_TEXT: 4, SHOW_COMMENT: 128 };
class DOMImplementation { hasFeature() { return true; } createHTMLDocument(title) { return new DOMParser().parseFromString("<title>" + (title || "") + "</title>", "text/html"); } createDocument() { return this.createHTMLDocument(); } }
class DOMParser { parseFromString(s, type) { // a document of its own it is not, but what most ask of one
  const f = $.fragment(), html = $.make("html", 0), head = $.make("head", 0), body = $.make("body", 0); $.put(html, f, null); $.put(head, html, null); $.put(body, html, null); $.setHtml(body, String(s)); O.defineProperty(f, "documentElement", { get: () => type === "text/html" ? html : body.firstElementChild }); set(f, "head", head); set(f, "body", body);
  for (const c of kids(body)) if (["title", "meta", "link", "style", "base"].includes(c.localName)) $.put(c, head, null); else if (c.nodeType !== 3 || c.data.trim()) break; get(f, "title", () => head.querySelector("title")?.text || ""); for (const k of ["createElement", "createTextNode", "createDocumentFragment", "importNode", "adoptNode"]) set(f, k, doc[k].bind(doc)); set(f, "getElementsByTagName", byTag.getElementsByTagName); set(f, "getElementsByClassName", byTag.getElementsByClassName); return f; } }
class XMLSerializer { serializeToString(n) { return n.nodeType === 1 ? n.outerHTML : html(n, false); } }
gets(P("Document"), parentNode); gets(P("Document"), byTag);
gets(P("Document"), {
  get documentElement() { return $.part(0); }, get head() { return $.part(1); }, get body() { return $.part(2); }, set body(n) { put(this.documentElement, n); }, get doctype() { return kids(this).find(n => n.nodeType === 10) || null; }, get defaultView() { return G; }, get readyState() { return state; }, get currentScript() { return running; }, get activeElement() { return focused || this.body; }, hasFocus() { return true; },
  getElementById(id) { return $.byId(String(id)); }, getElementsByName(s) { return live(() => found(this, '[name="' + CSS.escape(s) + '"]', true), NodeList); }, createElement(name) { return make(name); }, createElementNS(ns, name) { return make(name, ns === SVG ? 8 : ns === "http://www.w3.org/1998/Math/MathML" ? 16 : 0); }, createTextNode: textNode, createComment(s) { return $.comment(String(s)); }, createDocumentFragment() { return $.fragment(); },
  createAttribute(k) { return new Attr(null, low(k), ""); }, createEvent(kind) { kind = low(kind); const C = { customevent: "CustomEvent", mouseevent: "MouseEvent", mouseevents: "MouseEvent", uievent: "UIEvent", uievents: "UIEvent", keyboardevent: "KeyboardEvent", touchevent: "TouchEvent" }[kind] || "Event"; return new G[C](""); }, createRange() { return new Range(); }, createTreeWalker(root, what = 0xFFFFFFFF, f) { return new TreeWalker(root, what, f); }, createNodeIterator(root, what = 0xFFFFFFFF, f) { return new TreeWalker(root, what, f); },
  importNode(n, deep) { return copied(n, !!deep); }, adoptNode(n) { if (n.parentNode) out(n); return n; }, elementFromPoint(x, y) { const n = $.at(x, y); return n && n.nodeType !== 1 ? n.parentElement : n; }, elementsFromPoint(x, y) { const a = []; for (let n = this.elementFromPoint(x, y); n; n = n.parentElement) a.push(n); return a; }, getSelection() { return selection; }, execCommand() { return false; }, queryCommandSupported() { return false; },
  get title() { const t = found(this, "title", false); return t ? words(t.textContent).join(" ") : ""; }, set title(s) { let t = found(this, "title", false); if (!t && this.head) put(this.head, t = $.make("title", 0)); if (t) t.textContent = s; },
  get URL() { return here; }, get documentURI() { return here; }, get location() { return location; }, set location(v) { location.href = v; }, get domain() { return location.hostname; }, set domain(v) {}, get referrer() { return ""; }, get cookie() { return ""; }, set cookie(v) {}, get characterSet() { return "UTF-8"; }, get charset() { return "UTF-8"; }, get contentType() { return "text/html"; }, get compatMode() { return $.view(6) ? "BackCompat" : "CSS1Compat"; }, get dir() { return this.documentElement?.dir || ""; }, get lastModified() { return ""; }, get designMode() { return "off"; },
  get hidden() { return false; }, get visibilityState() { return "visible"; }, get scrollingElement() { return this.documentElement; }, get fullscreenElement() { return null; }, get pointerLockElement() { return null; }, get styleSheets() { return found(this, "style", true).map(n => n.sheet); }, get adoptedStyleSheets() { return this[STYLE] || []; }, set adoptedStyleSheets(l) { set(this, STYLE, l); }, get implementation() { return new DOMImplementation(); }, get fonts() { const f = new EventTarget(); return O.assign(f, { ready: Promise.resolve(f), status: "loaded", load: () => Promise.resolve([]), check: () => true, add() {} }); },
  get forms() { return live(() => found(this, "form", true)); }, get images() { return live(() => found(this, "img", true)); }, get links() { return live(() => found(this, "a[href]", true)); }, get scripts() { return live(() => found(this, "script", true)); }, get all() { return live(() => found(this, "*", true)); }, get embeds() { return []; }, get anchors() { return live(() => found(this, "a[name]", true)); },
  write(...a) { const s = a.join(""); if (state !== "loading" || !running) return void $.log(1, "document.write after the page has come is ignored"); const n = inside(this.body || this.documentElement, s), scripts = found(n, "script", true), p = running.parentNode; for (const x of scripts) if (!ready(x)) scripts.splice(scripts.indexOf(x), 1); let at = running[CONTENT] || running; const list = kids(n); if (p) for (const c of list) { put(p, c, at.nextSibling); at = c; } set(running, CONTENT, at);
    waiting.unshift(...scripts.map(x => { const item = { n: x, src: $.attr(x, "src") !== null, r: null }; if (item.src && !isMap(x)) loadThen(x, r => { item.r = r; }); return item; })); }, writeln(...a) { this.write(...a, "\n"); }, open() { return this; }, close() {} });

// --- addresses ---
let here = $.address();
const base = () => { const b = found(doc, "base[href]", false); if (!b) return here; try { return new URL($.attr(b, "href"), here).href; } catch (e) { return here; } };
const absolute = s => { try { return new URL(s, base()).href; } catch (e) { return null; } };
const PORTS = { "http:": "80", "https:": "443", "ws:": "80", "wss:": "443", "ftp:": "21" }, HEX = "0123456789ABCDEF";
const quote = (s, not) => { let r = ""; for (const c of s) { const n = c.codePointAt(0); r += n > 32 && n < 127 && !not.includes(c) ? c : n < 128 ? "%" + HEX[n >> 4] + HEX[n & 15] : encodeURIComponent(n >= 0xD800 && n < 0xE000 ? "\uFFFD" : c); } return r; };
const schemeOf = s => { const i = s.indexOf(":"); if (i < 1) return ""; for (let k = 0; k < i; k++) { const c = s[k].toLowerCase(); if (!(c >= "a" && c <= "z" || k && (c >= "0" && c <= "9" || "+-.".includes(c)))) return ""; } return s.slice(0, i + 1).toLowerCase(); };
const flat = path => { const o = []; path.forEach((p, i) => { const l = i === path.length - 1, d = p.split("%2e").join(".").split("%2E").join("."); if (d === "..") { o.pop(); if (l) o.push(""); } else if (d === ".") { if (l) o.push(""); } else o.push(p); }); return o; };
const readUrl = (s, b) => { // -> its parts, or null
  s = s.trim().split("\n").join("").split("\t").join("").split("\r").join(""); const u = { scheme: "", user: "", pass: "", host: null, port: "", path: [], query: null, hash: null }, bad = null; let i = s.indexOf("#"); if (i >= 0) { u.hash = quote(s.slice(i + 1), ' "<>`'); s = s.slice(0, i); }
  u.scheme = schemeOf(s); let special = u.scheme in PORTS; if (u.scheme) { s = s.slice(u.scheme.length); if (special && b && b.scheme === u.scheme && s[0] !== "/" && s[0] !== "\\") u.scheme = ""; }
  if (!u.scheme) { if (!b) return bad; if (b.opaque !== undefined && s) return bad; u.scheme = b.scheme; special = u.scheme in PORTS; if (b.opaque !== undefined) { u.opaque = b.opaque; u.query = b.query; return u; } } else b = null;
  const query = () => { const q = s.indexOf("?"); if (q >= 0) { u.query = quote(s.slice(q + 1), special ? ' "#<>\'' : ' "#<>'); s = s.slice(0, q); } };
  if (!b && !special && s[0] !== "/") { query(); u.opaque = s; return u; }
  query(); if (special) s = s.split("\\").join("/");
  if (s.startsWith("//") || special && !b) { while (s[0] === "/" && (special || u.host === null)) { s = s.slice(1); if (!special && u.host === null && s[0] === "/") { s = s.slice(1); break; } } let e = s.indexOf("/"); if (e < 0) e = s.length; let a = s.slice(0, e); s = s.slice(e); const at = a.lastIndexOf("@"); if (at >= 0) { const [n, ...p] = a.slice(0, at).split(":"); u.user = quote(n, '/:;=@[\\]^|?"#<>`{}'); u.pass = quote(p.join(":"), '/:;=@[\\]^|?"#<>`{}'); a = a.slice(at + 1); }
    const six = a[0] === "[" ? a.indexOf("]") : -1, c = a.indexOf(":", six + 1); if (c >= 0) { const p = a.slice(c + 1); for (const d of p) if (d < "0" || d > "9") return bad; if (p && +p > 65535) return bad; u.port = p && String(+p) !== PORTS[u.scheme] ? String(+p) : ""; a = a.slice(0, c); }
    try { a = special ? decodeURIComponent(a).toLowerCase() : a; } catch (e) { return bad; } if (special) { if (!a && u.scheme !== "file:") return bad; for (const c of a) if (" #%/<>?@\\^|".includes(c) || c < " ") return bad; const l = a.split("."); if (l.length <= 4 && l.every(p => p && !isNaN(p)) ) { const v = l.map(Number); let ip = 0; for (let k = 0; k < v.length; k++) { if (k < v.length - 1 && v[k] > 255 || k === v.length - 1 && v[k] >= 256 ** (5 - v.length)) return bad; ip += v[k] * 256 ** (k === v.length - 1 ? 0 : 3 - k); } a = [24, 16, 8, 0].map(k => Math.floor(ip / 2 ** k) % 256).join("."); } } u.host = a; }
  else if (b) { u.host = b.host; u.port = b.port; u.user = b.user; u.pass = b.pass; if (!s) { u.path = b.path; if (u.query === null) u.query = b.query; return u; } }
  let path = s.split("/"); if (s[0] === "/") path.shift(); else if (b && s) path = b.path.slice(0, -1).concat(path); else if (!s) path = special ? [""] : []; u.path = flat(path.map(p => quote(p, ' "#<>?`{}^'))); if (special && !u.path.length) u.path = [""]; return u; };
const writeUrl = u => u.scheme + (u.opaque !== undefined ? u.opaque : (u.host !== null ? "//" + (u.user || u.pass ? u.user + (u.pass ? ":" + u.pass : "") + "@" : "") + u.host + (u.port ? ":" + u.port : "") : "") + (u.path.length ? "/" + u.path.join("/") : "")) + (u.query !== null ? "?" + u.query : "") + (u.hash !== null ? "#" + u.hash : "");
const plus = s => quote(s, "!\"#$%&'()+,/:;<=>?@[\\]^`{|}~").split("%20").join("+"), unplus = s => { s = s.split("+").join(" "); try { return decodeURIComponent(s); } catch (e) { return s; } };
class URLSearchParams { constructor(o = "") { set(this, "\x01l", []); set(this, "\x01u", null); if (typeof o === "object" && o !== null) { if (o[Symbol.iterator]) for (const [k, v] of o) this.append(k, v); else for (const k of O.keys(o)) this.append(k, o[k]); } else this["\x01l"] = readQuery(String(o)); }
  append(k, v) { this["\x01l"].push([String(k), String(v)]); touch(this); } delete(k, v) { this["\x01l"] = this["\x01l"].filter(p => p[0] !== String(k) || v !== undefined && p[1] !== String(v)); touch(this); } get(k) { const p = this["\x01l"].find(p => p[0] === String(k)); return p ? p[1] : null; } getAll(k) { return this["\x01l"].filter(p => p[0] === String(k)).map(p => p[1]); } has(k, v) { return this["\x01l"].some(p => p[0] === String(k) && (v === undefined || p[1] === String(v))); }
  set(k, v) { k = String(k); const l = this["\x01l"], i = l.findIndex(p => p[0] === k); if (i < 0) l.push([k, String(v)]); else { l[i][1] = String(v); this["\x01l"] = l.filter((p, j) => j <= i || p[0] !== k); } touch(this); } sort() { this["\x01l"].sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0); touch(this); } forEach(f, me) { for (const [k, v] of [...this["\x01l"]]) f.call(me, v, k, this); }
  get size() { return this["\x01l"].length; } entries() { return this["\x01l"].map(p => [...p])[Symbol.iterator](); } keys() { return this["\x01l"].map(p => p[0])[Symbol.iterator](); } values() { return this["\x01l"].map(p => p[1])[Symbol.iterator](); } [Symbol.iterator]() { return this.entries(); } toString() { return this["\x01l"].map(p => plus(p[0]) + "=" + plus(p[1])).join("&"); } }
const readQuery = s => (s[0] === "?" ? s.slice(1) : s).split("&").filter(p => p).map(p => { const i = p.indexOf("="); return i < 0 ? [unplus(p), ""] : [unplus(p.slice(0, i)), unplus(p.slice(i + 1))]; });
const touch = q => { const u = q["\x01u"]; if (u) u["\x01p"].query = q["\x01l"].length ? q.toString() : null; };
class URL { constructor(s, b) { let from = null; if (b !== undefined) { from = readUrl(String(b), null); if (!from) throw new TypeError("Failed to construct 'URL': Invalid base URL"); } const u = readUrl(String(s), from); if (!u) throw new TypeError("Failed to construct 'URL': Invalid URL"); set(this, "\x01p", u); }
  get href() { return writeUrl(this["\x01p"]); } set href(s) { const u = readUrl(String(s), null); if (!u) throw new TypeError("Invalid URL"); this["\x01p"] = u; } get origin() { const u = this["\x01p"]; return u.scheme === "blob:" ? new URL(u.opaque).origin : u.scheme in PORTS && u.host ? u.scheme + "//" + this.host : "null"; } get protocol() { return this["\x01p"].scheme; } set protocol(s) { s = String(s).split(":")[0].toLowerCase() + ":"; if (s in PORTS) this["\x01p"].scheme = s; }
  get username() { return this["\x01p"].user; } set username(s) { this["\x01p"].user = quote(String(s), '/:;=@[\\]^|?"#<>`{}'); } get password() { return this["\x01p"].pass; } set password(s) { this["\x01p"].pass = quote(String(s), '/:;=@[\\]^|?"#<>`{}'); }
  get host() { const u = this["\x01p"]; return (u.host || "") + (u.port ? ":" + u.port : ""); } set host(s) { this.href = this.protocol + "//" + s + this.pathname + this.search + this.hash; } get hostname() { return this["\x01p"].host || ""; } set hostname(s) { this["\x01p"].host = low(s); } get port() { return this["\x01p"].port; } set port(s) { s = String(s); this["\x01p"].port = s === PORTS[this.protocol] ? "" : s; }
  get pathname() { const u = this["\x01p"]; return u.opaque ?? (u.path.length ? "/" + u.path.join("/") : ""); } set pathname(s) { s = String(s); this["\x01p"].path = flat((s[0] === "/" ? s.slice(1) : s).split("/").map(p => quote(p, ' "#<>?`{}'))); } get search() { const q = this["\x01p"].query; return q ? "?" + q : ""; } set search(s) { s = String(s); if (s[0] === "?") s = s.slice(1); this["\x01p"].query = s ? quote(s, ' "#<>\'') : null; if (this["\x01q"]) this["\x01q"]["\x01l"] = readQuery(s); }
  get hash() { const h = this["\x01p"].hash; return h ? "#" + h : ""; } set hash(s) { s = String(s); if (s[0] === "#") s = s.slice(1); this["\x01p"].hash = s ? quote(s, ' "<>`') : null; } get searchParams() { return kept(this, "\x01q", () => { const q = new URLSearchParams(this.search); set(q, "\x01u", this); return q; }); } toString() { return this.href; } toJSON() { return this.href; }
  static canParse(s, b) { try { new URL(s, b); return true; } catch (e) { return false; } } static parse(s, b) { try { return new URL(s, b); } catch (e) { return null; } } static createObjectURL(b) { const u = "blob:" + location.origin + "/" + ++last; blobs.set(u, b); return u; } static revokeObjectURL(u) { blobs.delete(u); } }
const blobs = new Map();
const aimAt = (u, pop) => { const old = here; here = u; $.address(u); if (pop && old !== u) fire(G, "popstate", "PopStateEvent"); $.aim(new URL(u).hash.slice(1)); if (old !== u) soon(() => fire(G, "hashchange", "HashChangeEvent", { oldURL: old, newURL: u })); };
const follow = (url, how = 0) => { url = absolute(url) || url; if (low(url).startsWith("javascript:")) { try { $.eval(decodeURIComponent(url.slice(11))); } catch (e) { report(e); } return; } const cut = u => u.split("#")[0]; if (url.includes("#") && cut(url) === cut(here)) { if (!how && url !== here) { past.length = ++spot; past[spot] = { state: null, url }; } return aimAt(url, true); } if (!url.startsWith("http")) return void $.log(1, "not a page: " + url); $.go(url, how); };
class Location { get href() { return here; } set href(v) { follow(String(v)); } assign(v) { follow(String(v)); } replace(v) { follow(String(v), 1); } reload() { $.go(here, 2); } toString() { return here; } get origin() { return new URL(here).origin; } get ancestorOrigins() { return []; } }
{ const o = {}; for (const k of ["protocol", "host", "hostname", "port", "pathname", "search", "hash"]) O.defineProperty(o, k, { get() { return new URL(here)[k]; }, set(v) { const u = new URL(here); u[k] = v; follow(u.href); }, enumerable: true, configurable: true }); gets(Location.prototype, o); }
const location = O.create(Location.prototype), past = [{ state: null, url: here }]; let spot = 0;
const move = n => { if (!n) return $.go(here, 2); const i = spot + n; if (!past[i]) { if (i < 0) $.go("", 3); return; } const old = here; spot = i; here = past[i].url; $.address(here); fire(G, "popstate", "PopStateEvent", { state: past[i].state }); if (old.split("#")[0] === here.split("#")[0] && old !== here) fire(G, "hashchange", "HashChangeEvent", { oldURL: old, newURL: here }); };
const copyOf = v => G.structuredClone(v), newPlace = (state, url, add) => { if (url !== undefined && url !== null) { url = absolute(String(url)); if (!url || new URL(url).origin !== location.origin) fail("SecurityError", "A history state object with URL '" + url + "' cannot be created in a document with origin '" + location.origin + "'."); } else url = here; if (add) past.length = ++spot; past[spot] = { state: copyOf(state), url }; here = url; $.address(here); };
class History { get length() { return past.length; } get state() { return past[spot].state; } get scrollRestoration() { return "auto"; } set scrollRestoration(v) {} pushState(s, t, url) { newPlace(s, url, true); } replaceState(s, t, url) { newPlace(s, url, false); } go(n = 0) { soon(() => move(Math.trunc(n))); } back() { this.go(-1); } forward() { this.go(1); } }

// --- window ---
const mediaParts = (text, separator) => {
  let depth = 0, from = 0, parts = [];
  for (let i = 0; i < text.length; i++) {
    if (text[i] === "(") depth++;
    else if (text[i] === ")") depth--;
    if (depth < 0) return [];
    if (!depth && text.startsWith(separator, i)) { parts.push(text.slice(from, i)); from = i + separator.length; i = from - 1; }
  }
  parts.push(text.slice(from) + ")".repeat(depth));
  return parts;
};
const mediaNumber = (text, feature) => {
  const ratio = /^([\d.]+)(?:\s*\/\s*([\d.]+))?$/.exec(text);
  if (feature === "aspect-ratio" || feature === "device-aspect-ratio") return ratio ? +ratio[1] / +(ratio[2] || 1) : NaN;
  const m = /^([+-]?(?:\d*\.\d+|\d+))([a-z]*)$/.exec(text);
  if (!m) return NaN;
  const value = +m[1], unit = m[2];
  if (feature === "resolution") return unit === "dpi" ? value / 96 : unit === "dpcm" ? value * 2.54 / 96 : unit === "dppx" || unit === "x" ? value : NaN;
  if (feature === "device-pixel-ratio" || feature === "-webkit-device-pixel-ratio" || feature === "color" || feature === "monochrome" || feature === "color-index" || feature === "grid") return unit ? NaN : value;
  return value * ({ px: 1, em: 16, rem: 16, in: 96, cm: 96 / 2.54, mm: 96 / 25.4, q: 96 / 101.6, pt: 96 / 72, pc: 16,
    vw: G.innerWidth / 100, vh: G.innerHeight / 100, vmin: Math.min(G.innerWidth, G.innerHeight) / 100, vmax: Math.max(G.innerWidth, G.innerHeight) / 100 }[unit] ?? (value === 0 && !unit ? 1 : NaN));
};
const mediaDiscrete = { color: 8, "color-index": 0, monochrome: 0, grid: 0, pointer: "coarse", "any-pointer": "coarse", hover: "none", "any-hover": "none",
    "prefers-color-scheme": "light", "prefers-reduced-motion": "no-preference", "prefers-contrast": "no-preference", "forced-colors": "none",
    "display-mode": "browser", "color-gamut": "srgb", update: "fast", "overflow-block": "scroll", "overflow-inline": "scroll" };
const mediaValue = name => {
  const w = G.innerWidth, h = G.innerHeight;
  if (name === "width" || name === "device-width") return w;
  if (name === "height" || name === "device-height") return h;
  if (name === "aspect-ratio" || name === "device-aspect-ratio") return w / h;
  if (name === "orientation") return w > h ? "landscape" : "portrait";
  if (["resolution", "device-pixel-ratio", "-webkit-device-pixel-ratio"].includes(name)) return G.devicePixelRatio;
  return O.hasOwn(mediaDiscrete, name) ? mediaDiscrete[name] : undefined;
};
const mediaCompare = (a, op, b) => op === "=" ? a === b : op === "<" ? a < b : op === "<=" ? a <= b : op === ">" ? a > b : a >= b;
const mediaFeature = text => {
  const sides = text.split(":").map(s => s.trim()); let name = sides[0], op = "=";
  if (sides.length === 2 && sides[1]) {
    if (name.startsWith("-webkit-min-") || name.startsWith("-webkit-max-")) { op = name.startsWith("-webkit-min-") ? ">=" : "<="; name = "-webkit-" + name.slice(12); }
    else if (name.startsWith("min-") || name.startsWith("max-")) { op = name.startsWith("min-") ? ">=" : "<="; name = name.slice(4); }
    const have = mediaValue(name);
    return typeof have === "number" ? mediaCompare(have, op, mediaNumber(sides[1], name)) : op === "=" && have === sides[1];
  }
  if (/^[a-z-]+$/.test(text)) { const value = mediaValue(text); return !!value && value !== "none" && value !== "no-preference"; }
  const parts = text.split(/(<=|>=|[<>=])/).map(s => s.trim());
  if (parts.length === 3 || parts.length === 5) {
    const index = parts.findIndex((s, i) => !(i & 1) && typeof mediaValue(s) === "number"), feature = parts[index];
    if (index < 0 || parts.length === 5 && (index !== 2 || parts[1][0] !== parts[3][0] || parts[1] === "=")) return false;
    const value = i => i === index ? mediaValue(feature) : mediaNumber(parts[i], feature);
    return mediaCompare(value(0), parts[1], value(2)) && (parts.length === 3 || mediaCompare(value(2), parts[3], value(4)));
  }
  return null;
};
const mediaCondition = text => {
  const and = mediaParts(text, " and "), or = mediaParts(text, " or ");
  if (!and.length || !or.length || and.length > 1 && or.length > 1) return null;
  if (and.length > 1 || or.length > 1) {
    const terms = (and.length > 1 ? and : or).map(mediaCondition);
    return terms.includes(null) ? null : and.length > 1 ? terms.every(Boolean) : terms.some(Boolean);
  }
  if (text.startsWith("not ")) { const result = mediaCondition(text.slice(4).trim()); return result === null ? null : !result; }
  if (!text.startsWith("(") || !text.endsWith(")")) return null;
  text = text.slice(1, -1).trim();
  return text.startsWith("(") || text.startsWith("not ") ? mediaCondition(text) : mediaFeature(text);
};
const mediaSingle = text => {
  if (text.startsWith("(") || text.startsWith("not (")) return mediaCondition(text);
  const m = /^(?:(not|only) )?([a-z][\w-]*)(?: and (.+))?$/.exec(text);
  if (!m || ["not", "only", "and", "or"].includes(m[2]) || m[3] && mediaParts(m[3], " or ").length > 1) return null;
  const condition = m[3] ? mediaCondition(m[3]) : true;
  if (condition === null) return null;
  const matches = (m[2] === "all" || m[2] === "screen") && condition;
  return m[1] === "not" ? !matches : matches;
};
const mediaList = text => {
  text = low(text).replace(/\s+/g, " ").trim();
  if (!text) return [];
  const parts = mediaParts(text, ",");
  return (parts.length ? parts : [text]).map(s => {
    s = s.trim().replace(/\(\s+/g, "(").replace(/\s+\)/g, ")").replace(/\s*:\s*/g, ": ").replace(/\s*(<=|>=|[<>=])\s*/g, " $1 ").replace(/\s*\/\s*/g, " / ");
    return mediaSingle(s) === null ? "not all" : s;
  });
};
const queries = new Set(), QUERY = "\x01query", QUERY_TEXT = "\x01queryText", QUERY_MATCH = "\x01was";
const watchQuery = q => {
  if (q[LIST]?.change?.some(l => l.f && !l.gone)) { if (!queries.has(q)) { q[QUERY_MATCH] = q.matches; queries.add(q); $.look(1); } }
  else queries.delete(q);
};
class MediaQueryList extends EventTarget {
  constructor() { throw new TypeError("Illegal constructor"); }
  get media() { return this[QUERY_TEXT]; }
  get matches() { const list = this[QUERY]; return !list.length || list.some(mediaSingle); }
  addEventListener(...args) { super.addEventListener(...args); watchQuery(this); }
  removeEventListener(...args) { super.removeEventListener(...args); watchQuery(this); }
  addListener(f) { this.addEventListener("change", f); }
  removeListener(f) { this.removeEventListener("change", f); }
}
on(MediaQueryList.prototype, ["change"], watchQuery);
const matchMedia = function (text) {
  if (!arguments.length) throw new TypeError("matchMedia requires a query");
  const list = mediaList(text); let serialized = "";
  for (const part of list) serialized += (serialized ? ", " : "") + part;
  const q = O.create(MediaQueryList.prototype); set(q, QUERY, list); set(q, QUERY_TEXT, serialized); set(q, QUERY_MATCH, false); return q;
};
const mediaChanged = () => {
  for (const q of [...queries]) {
    const matches = q.matches;
    if (matches !== q[QUERY_MATCH]) { q[QUERY_MATCH] = matches; fire(q, "change", "MediaQueryListEvent", { matches, media: q.media }); }
    watchQuery(q);
  }
};
const STORAGE_MAP = "\x01m", STORAGE_KIND = "\x01storage", STORAGE_TEXT = "\x01saved";
const parseStore = text => { try { return new Map(JSON.parse(text).filter(p => Array.isArray(p) && p.length === 2 && typeof p[0] === "string" && typeof p[1] === "string")); } catch (e) { return new Map(); } };
// Only the active page runs. Re-read on the first access of each turn
// so Object.keys does not ask the host for the entire store for each key.
let storageTurn = 0;
const storageSeen = new WeakMap();
const mapOf = s => {
  if (depth && storageSeen.get(s) === storageTurn) return s[STORAGE_MAP];
  if (depth) storageSeen.set(s, storageTurn);
  const kind = s[STORAGE_KIND]; if (kind !== null) { const text = $.storageRead(kind); if (text !== null && text !== s[STORAGE_TEXT]) { s[STORAGE_MAP] = parseStore(text); s[STORAGE_TEXT] = text; } }
  return s[STORAGE_MAP];
};
const store = (s, m, text = JSON.stringify([...m])) => {
  const kind = s[STORAGE_KIND];
  if (text.length > 131072 || kind !== null && !$.storageWrite(kind, text)) fail("QuotaExceededError", "The storage quota has been exceeded.");
  s[STORAGE_MAP] = m; s[STORAGE_TEXT] = text;
};
class Storage {
  constructor() { throw new TypeError("Illegal constructor"); }
  get length() { return mapOf(this).size; } key(i) { return [...mapOf(this).keys()][i >>> 0] ?? null; }
  getItem(k) { return mapOf(this).get(String(k)) ?? null; }
  setItem(k, v) {
    k = String(k); v = String(v);
    const m = mapOf(this), saved = this[STORAGE_TEXT];
    if (m.get(k) === v) return;
    // The host stores an ordered array of pairs. Append one encoded pair
    // without serializing every previous key again during bulk imports.
    if (!m.has(k) && m.size && saved && saved.endsWith("]")) {
      const text = saved.slice(0,-1) + "," + JSON.stringify([k,v]) + "]";
      store(this, m, text);
      m.set(k,v);
      return;
    }
    const copy = new Map(m); copy.set(k, v); store(this, copy);
  }
  removeItem(k) { k = String(k); const m = mapOf(this); if (!m.has(k)) return; const copy = new Map(m); copy.delete(k); store(this, copy); }
  clear() { if (mapOf(this).size) store(this, new Map()); }
}
const storage = kind => {
  const s = O.create(Storage.prototype), text = $.storageRead?.(kind) ?? null;
  set(s, STORAGE_MAP, parseStore(text)); set(s, STORAGE_KIND, text === null ? null : kind); set(s, STORAGE_TEXT, text);
  if (!G.Proxy) return s; const own = k => typeof k === "string" && !(k in s);
  return new Proxy(s, { get(o, k) { if (own(k)) return mapOf(s).get(k); const v = s[k]; return typeof v === "function" ? v.bind(s) : v; }, set(o, k, v) { s.setItem(k, v); return true; }, has(o, k) { return k in s || mapOf(s).has(k); }, deleteProperty(o, k) { s.removeItem(k); return true; }, ownKeys: () => [...mapOf(s).keys()], getOwnPropertyDescriptor(o, k) { const v = mapOf(s).get(k); return v === undefined ? undefined : { value: v, writable: true, enumerable: true, configurable: true }; } });
};
const lazy = (name, make) => { let v; get(G, name, () => v === undefined ? v = make() : v, x => { set(G, name, x); }); };
lazy("localStorage", () => storage(0)); lazy("sessionStorage", () => storage(1)); lazy("crypto", () => ({ getRandomValues(a) { const n = new Uint8Array(a.buffer, a.byteOffset, a.byteLength); if (n.length > 65536) fail("QuotaExceededError", "too many"); for (let i = 0; i < n.length; i++) n[i] = $.random(); return a; }, randomUUID() { const h = Array.from({ length: 16 }, () => $.random()); h[6] = h[6] & 15 | 64; h[8] = h[8] & 63 | 128; const s = h.map(b => low(HEX[b >> 4] + HEX[b & 15])).join(""); return [s.slice(0, 8), s.slice(8, 12), s.slice(12, 16), s.slice(16, 20), s.slice(20)].join("-"); }, subtle: undefined }));
const navigator = { userAgent: "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Forth/1.0 Mobile", appName: "Netscape", appVersion: "5.0", appCodeName: "Mozilla", product: "Gecko", platform: "Linux armv8l", vendor: "", language: "en-US", languages: O.freeze(["en-US", "en"]), onLine: true, cookieEnabled: false, hardwareConcurrency: 1, maxTouchPoints: 5, doNotTrack: "1", webdriver: false, deviceMemory: 2, pdfViewerEnabled: false, plugins: [], mimeTypes: [], javaEnabled: () => false, sendBeacon: () => false, vibrate: () => false, getGamepads: () => [], clipboard: { writeText: () => Promise.reject(new DOMException("not there", "NotAllowedError")), readText: () => Promise.reject(new DOMException("not there", "NotAllowedError")) }, permissions: { query: () => Promise.resolve({ state: "denied", addEventListener() {} }) } };
const screen = { get width() { return $.view(0); }, get height() { return $.view(1); }, get availWidth() { return $.view(0); }, get availHeight() { return $.view(1); }, colorDepth: 24, pixelDepth: 24, orientation: { type: "portrait-primary", angle: 0, addEventListener() {}, removeEventListener() {}, lock: () => Promise.reject(new DOMException("no", "NotSupportedError")) } };
const CSS = { escape(s) { s = String(s); let r = ""; for (let i = 0; i < s.length; i++) { const c = s[i], n = s.charCodeAt(i), digit = n > 47 && n < 58; if (n >= 128 || c === "_" || n > 64 && n < 91 || n > 96 && n < 123 || c === "-" && s.length > 1 || digit && i && !(i === 1 && s[0] === "-")) r += c; else r += digit || n < 32 || n === 127 ? "\\" + n.toString(16) + " " : "\\" + c; } return r; }, supports(p, v) { return v === undefined ? !String(p).includes("selector(") : PROPS.includes(low(p)); } };
for (const [k, i] of O.entries({ innerWidth: 0, innerHeight: 1, outerWidth: 0, outerHeight: 1, devicePixelRatio: 2, scrollY: 3, pageYOffset: 3 })) get(G, k, () => $.view(i), v => set(G, k, v)); for (const k of ["scrollX", "pageXOffset", "screenX", "screenY", "screenLeft", "screenTop"]) set(G, k, 0);
const toY = (a, now) => typeof a[0] === "object" && a[0] !== null ? a[0].top ?? now : +a[1] || 0;
const windowProps = { window: G, self: G, top: G, parent: G, frames: G, document: doc, navigator, screen, CSS, customElements, history: new History(), name: "", closed: false, opener: null, length: 0, frameElement: null, isSecureContext: here.startsWith("https:"), crossOriginIsolated: false, status: "", visualViewport: null, chrome: undefined };
O.assign(windowProps, { DOMRect, DOMRectReadOnly: DOMRect, MutationObserver, NodeList, HTMLCollection, Attr, DOMTokenList, CSSStyleDeclaration, CSSStyleSheet, FormData, Range, TreeWalker, NodeFilter, DOMParser, XMLSerializer, DOMImplementation, URL, URLSearchParams, Location, History, Storage, MediaQueryList,
  matchMedia, getComputedStyle: n => styleOf(n, true), getSelection: () => selection, scrollTo(...a) { $.scroll(toY(a, G.scrollY)); }, scroll(...a) { $.scroll(toY(a, G.scrollY)); }, scrollBy(...a) { $.scroll(G.scrollY + toY(a, 0)); }, alert(s = "") { $.log(1, "alert: " + s); }, confirm(s = "") { $.log(1, "confirm: " + s); return false; }, prompt(s = "") { $.log(1, "prompt: " + s); return null; }, print() {}, open(u) { if (u) follow(String(u)); return null; }, close() {}, stop() {}, focus() {}, blur() {}, moveTo() {}, resizeTo() {},
  postMessage(data) { const d = copyOf(data); soon(() => fire(G, "message", "MessageEvent", { data: d, origin: location.origin, source: G })); }, reportError: report });
all(windowProps); get(G, "location", () => location, v => { follow(String(v)); });
{ delete G.WindowProperties; const names = $.names(); O.setPrototypeOf(names, EventTarget.prototype); O.setPrototypeOf(Window.prototype, names); try { O.setPrototypeOf(G, Window.prototype); } catch (e) {} }   // behind the window stand the elements that have an id
O.defineProperty(G, "window", { value: G, writable: false, configurable: false }); O.defineProperty(G, "document", { value: doc, writable: false, configurable: false });


// --- what is to be seen, and how large it is ---
const watchers = new Set();
class IntersectionObserver { constructor(f, o = {}) { set(this, "\x01f", f); set(this, "\x01m", new Map()); this.root = o.root || null; this.rootMargin = o.rootMargin || "0px 0px 0px 0px"; this.thresholds = [].concat(o.threshold ?? 0); } observe(n) { if (!this["\x01m"].has(n)) this["\x01m"].set(n, -1); watchers.add(this); $.look(1); } unobserve(n) { this["\x01m"].delete(n); } disconnect() { this["\x01m"].clear(); watchers.delete(this); } takeRecords() { return []; }
  "\x01look"() { const h = G.innerHeight, w = G.innerWidth, m = words(this.rootMargin).map(s => s.endsWith("%") ? parseFloat(s) * h / 100 : parseFloat(s) || 0), up = m[0] || 0, dn = m[2] ?? up, list = []; for (const [n, was] of this["\x01m"]) { const b = n.isConnected && $.box(n) ? n.getBoundingClientRect() : new DOMRect(), y0 = Math.max(b.top, -up), y1 = Math.min(b.bottom, h + dn), hit = b.width + b.height > 0 && y1 >= y0 && b.right >= 0 && b.left <= w, ratio = hit ? b.height ? (y1 - y0) / b.height : 1 : 0; let step = hit ? 1 : 0; for (const t of this.thresholds) if (hit && ratio >= t && t > 0) step++; if (hit && !this.thresholds.some(t => ratio >= t)) step = 0; if (step !== was) { this["\x01m"].set(n, step); list.push({ target: n, isIntersecting: step > 0, intersectionRatio: ratio, boundingClientRect: b, intersectionRect: new DOMRect(b.x, y0, b.width, Math.max(0, y1 - y0)), rootBounds: new DOMRect(0, -up, w, h + up + dn), time: $.now() }); } } return list; } }
class ResizeObserver { constructor(f) { set(this, "\x01f", f); set(this, "\x01m", new Map()); } observe(n) { this["\x01m"].set(n, ""); watchers.add(this); $.look(1); } unobserve(n) { this["\x01m"].delete(n); } disconnect() { this["\x01m"].clear(); watchers.delete(this); }
  "\x01look"() { const list = []; for (const [n, was] of this["\x01m"]) { const b = boxOf(n), k = b[2] + "x" + b[3]; if (k === was) continue; this["\x01m"].set(n, k); const pad = s => parseFloat($.seen(n, "padding-" + s)) || 0, w = Math.max(0, b[2] - border(n, "left") - border(n, "right") - pad("left") - pad("right")), h = Math.max(0, b[3] - border(n, "top") - border(n, "bottom") - pad("top") - pad("bottom")), s = [{ inlineSize: w, blockSize: h }]; list.push({ target: n, contentRect: new DOMRect(pad("left"), pad("top"), w, h), borderBoxSize: [{ inlineSize: b[2], blockSize: b[3] }], contentBoxSize: s, devicePixelContentBoxSize: s }); } return list; } }
const look = () => { for (const o of [...watchers].sort((a, b) => (b instanceof ResizeObserver) - (a instanceof ResizeObserver))) { const list = o["\x01look"](); if (list.length) try { o["\x01f"].call(o, list, o); } catch (e) { report(e); } } if (!watchers.size && !queries.size) $.look(0); };

// --- the network: dom.fth fetches, one after the other, and says no where a page may not read ---
const answers = new Map(), queue = []; let asked = 0, out1 = 0;           // out1: the one that is asked just now
const ask = (method, url, head, body, how) => { queue.push([++asked, method, url, head, body, how]); askNext(); return asked; };
const askNext = () => { if (!out1 && queue.length) { const q = queue.shift(); out1 = q[0]; $.send(...q); } };
const forget = id => { answers.delete(id); const i = queue.findIndex(q => q[0] === id); if (i >= 0) queue.splice(i, 1); else if (out1 === id) { out1 = 0; $.abort(); askNext(); } };
const lines = h => { const a = []; for (const l of h.split("\n")) { const i = l.indexOf(":"); if (i > 0) a.push([low(l.slice(0, i)).trim(), l.slice(i + 1).trim()]); } return a; };
const answer = (status, head, url, body, w, h) => { const id = out1, f = answers.get(id); out1 = 0; askNext(); if (!f) return; answers.delete(id); f({ status, ok: status > 199 && status < 300, head, url, body, w, h, text: () => $.utf8(body) }); };
class MessagePort extends EventTarget { constructor() { super(); set(this, "\x01q", []); set(this, "\x01open", 0); set(this, "\x01to", null); }
  postMessage(v) { const to = this["\x01to"]; if (!to) return; to["\x01q"].push(clone(v)); if (to["\x01open"]) handOut(to); } start() { if (!this["\x01open"]) { this["\x01open"] = 1; handOut(this); } } close() { const to = this["\x01to"]; this["\x01to"] = null; if (to) to["\x01to"] = null; } }
const handOut = p => timer(() => { if (p["\x01q"].length) fire(p, "message", "MessageEvent", { data: p["\x01q"].shift(), ports: [] }); if (p["\x01q"].length) handOut(p); }, 0, NONE);
on(MessagePort.prototype, ["message", "messageerror"]); { const d = O.getOwnPropertyDescriptor(MessagePort.prototype, "onmessage"); get(MessagePort.prototype, "onmessage", d.get, function (f) { d.set.call(this, f); if (f) this.start(); }); }
class MessageChannel { constructor() { const a = this.port1 = new MessagePort(), b = this.port2 = new MessagePort(); a["\x01to"] = b; b["\x01to"] = a; } }
class PerformanceObserver { constructor() {} observe() {} disconnect() {} takeRecords() { return []; } static get supportedEntryTypes() { return []; } }
class ShadowRoot { constructor() { throw new TypeError("Illegal constructor"); } } // nobody has one; scripts ask with instanceof
const AbortSignal = class AbortSignal extends EventTarget { constructor() { super(); this.aborted = false; this.reason = undefined; } throwIfAborted() { if (this.aborted) throw this.reason; } static abort(r) { const c = new AbortController(); c.abort(r); return c.signal; } static timeout(ms) { const c = new AbortController(); G.setTimeout(() => c.abort(new DOMException("signal timed out", "TimeoutError")), ms); return c.signal; } static any(l) { const c = new AbortController(); for (const s of l) if (s.aborted) c.abort(s.reason); else s.addEventListener("abort", () => c.abort(s.reason)); return c.signal; } };
on(AbortSignal.prototype, ["abort"]);
class AbortController { constructor() { this.signal = new AbortSignal(); } abort(reason = new DOMException("signal is aborted without reason", "AbortError")) { const s = this.signal; if (s.aborted) return; s.aborted = true; s.reason = reason; fire(s, "abort"); } }
class Headers { constructor(o) { set(this, "\x01m", new Map()); if (o) if (o[Symbol.iterator]) for (const [k, v] of o) this.append(k, v); else for (const k of O.keys(o)) this.append(k, o[k]); } append(k, v) { k = low(k); const m = this["\x01m"], old = m.get(k); m.set(k, old === undefined ? String(v).trim() : old + ", " + v); } set(k, v) { this["\x01m"].set(low(k), String(v).trim()); } get(k) { return this["\x01m"].get(low(k)) ?? null; } has(k) { return this["\x01m"].has(low(k)); } delete(k) { this["\x01m"].delete(low(k)); }
  forEach(f, me) { for (const [k, v] of this) f.call(me, v, k, this); } keys() { return [...this].map(p => p[0])[Symbol.iterator](); } values() { return [...this].map(p => p[1])[Symbol.iterator](); } entries() { return this[Symbol.iterator](); } getSetCookie() { return []; } [Symbol.iterator]() { return [...this["\x01m"]].sort((a, b) => a[0] < b[0] ? -1 : 1)[Symbol.iterator](); } }
// bytes are kept as text with one character for each
const bytes = s => { const buf=$.binary(s); if(buf!==undefined)return buf; const a = new Uint8Array(s.length); for (let i = 0; i < a.length; i++) a[i] = s.charCodeAt(i); return a.buffer; };
const latin = G.pxlatin || $.latin, bytesOf = v => v === undefined || v === null ? "" : v instanceof Blob ? v["\x01b"] : v instanceof ArrayBuffer ? latin(new Uint8Array(v)) : ArrayBuffer.isView(v) ? latin(new Uint8Array(v.buffer, v.byteOffset, v.byteLength)) : $.toUtf8(String(v));
class Blob { constructor(parts = [], o = {}) { set(this, "\x01b", [...parts].map(bytesOf).join("")); this.type = low(o.type || ""); this.size = this["\x01b"].length; } text() { return Promise.resolve($.utf8(this["\x01b"])); } arrayBuffer() { return Promise.resolve(bytes(this["\x01b"])); } slice(a, b, type = "") { return raw(this["\x01b"].slice(a, b), type); } }
const raw = (s, type = "") => { const b = new Blob([], { type }); b["\x01b"] = s; b.size = s.length; return b; };
class File extends Blob { constructor(parts, name, o = {}) { super(parts, o); this.name = String(name); this.lastModified = o.lastModified ?? Date.now(); } }
class FileReader extends EventTarget { constructor() { super(); this.result = null; this.readyState = 0; this.error = null; } static #give(r, v) { r.readyState = 1; soon(() => { r.readyState = 2; r.result = v; for (const t of ["load", "loadend"]) { const ev = new G.ProgressEvent(t); ev.target = r; if (typeof r["on" + t] === "function") r["on" + t](ev); dispatch(r, ev); } }); } readAsText(b) { FileReader.#give(this, $.utf8(b["\x01b"])); } readAsArrayBuffer(b) { FileReader.#give(this, bytes(b["\x01b"])); } readAsBinaryString(b) { FileReader.#give(this, b["\x01b"]); } readAsDataURL(b) { FileReader.#give(this, "data:" + (b.type || "application/octet-stream") + ";base64," + btoa(b["\x01b"])); } abort() {} }
const Body = { "\x01take"() { if (this.bodyUsed) return Promise.reject(new TypeError("body stream already read")); this.bodyUsed = true; return Promise.resolve(this["\x01b"]); }, text() { return this["\x01take"]().then($.utf8); }, json() { return this.text().then(JSON.parse); }, arrayBuffer() { return this["\x01take"]().then(bytes); }, bytes() { return this.arrayBuffer().then(b => new Uint8Array(b)); }, blob() { return this["\x01take"]().then(s => raw(s, this.headers.get("content-type") || "")); }, formData() { return this.text().then(s => { const f = new FormData(); for (const [k, v] of new URLSearchParams(s)) f.append(k, v); return f; }); } };
const typeOfBody = b => typeof b === "string" ? "text/plain;charset=UTF-8" : b instanceof URLSearchParams ? "application/x-www-form-urlencoded;charset=UTF-8" : b instanceof Blob ? b.type : "";
const formBody = b => { if (!(b instanceof FormData)) return [bytesOf(b), typeOfBody(b)]; const line = "----forth" + $.random() + $.random() + ++last; let s = ""; for (const [k, v] of b) s += "--" + line + "\r\nContent-Disposition: form-data; name=\"" + $.toUtf8(k) + "\"" + (v instanceof Blob ? "; filename=\"" + $.toUtf8(v.name || "blob") + "\"\r\nContent-Type: " + (v.type || "application/octet-stream") : "") + "\r\n\r\n" + bytesOf(v) + "\r\n"; return [s + "--" + line + "--\r\n", "multipart/form-data; boundary=" + line]; };
class Request { constructor(u, o = {}) { const from = u instanceof Request ? u : null; this.url = from ? from.url : absolute(String(u)); if (!this.url) throw new TypeError("Failed to parse URL from " + u); this.method = String(o.method || from?.method || "GET").toUpperCase(); this.headers = new Headers(o.headers || from?.headers); this.mode = o.mode || from?.mode || "cors"; this.credentials = "same-origin"; this.cache = o.cache || "default"; this.redirect = o.redirect || from?.redirect || "follow"; this.referrer = "about:client"; this.signal = o.signal || from?.signal || new AbortSignal(); this.bodyUsed = false;
  const b = o.body; if (b != null && (this.method === "GET" || this.method === "HEAD")) throw new TypeError("Failed to construct 'Request': Request with GET/HEAD method cannot have body."); const [s, type] = b == null ? [from ? from["\x01b"] : "", ""] : formBody(b); set(this, "\x01b", s); if (type && !this.headers.has("content-type")) this.headers.set("content-type", type); } clone() { return new Request(this); } }
class Response { constructor(b = null, o = {}) { const [s, type] = b == null ? ["", ""] : formBody(b); this.status = o.status ?? 200; this.statusText = o.statusText ?? ""; this.ok = this.status > 199 && this.status < 300; this.headers = new Headers(o.headers); if (type && !this.headers.has("content-type")) this.headers.set("content-type", type); this.url = ""; this.redirected = false; this.type = "default"; this.bodyUsed = false; this.body = null; set(this, "\x01b", s); }
  clone() { const r = new Response(null, this); r["\x01b"] = this["\x01b"]; r.url = this.url; return r; } static json(v, o = {}) { return new Response(JSON.stringify(v), { ...o, headers: { "content-type": "application/json", ...o.headers } }); } static error() { const r = new Response(); r.status = 0; r.ok = false; r.type = "error"; return r; } static redirect(url, status = 302) { return new Response(null, { status, headers: { location: url } }); } }
for (const c of [Request, Response]) { gets(c.prototype, Body); c.prototype["\x01take"] = Body["\x01take"]; }
const afar = u => new URL(u).origin !== location.origin && u.startsWith("http"), opaque = type => { const r = Response.error(); r.type = type; return r; };
const respond = (r, req) => { const p = new Response(null, { status: r.status || 200, headers: lines(r.head) }); p["\x01b"] = r.body; p.url = r.url || req.url; p.redirected = p.url !== req.url.split("#")[0]; p.type = afar(p.url) ? "cors" : "basic"; return p; };
const inline = u => { // data: and blob: addresses need no network
  if (u.startsWith("blob:")) { const b = blobs.get(u); return b ? { status: 200, head: "content-type:" + b.type, url: u, body: b["\x01b"] } : null; } const i = u.indexOf(","); if (i < 0) return null; let type = u.slice(5, i), s = u.slice(i + 1).split("#")[0]; const b64 = type.endsWith(";base64"); if (b64) type = type.slice(0, -7); s = b64 ? atob(decodeURIComponent(s)) : unquote(s); return { status: 200, head: "content-type:" + (type || "text/plain;charset=US-ASCII"), url: u, body: s }; };
const unquote = s => { let r = ""; for (let i = 0; i < s.length; i++) { const n = s[i] === "%" ? parseInt(s.slice(i + 1, i + 3), 16) : NaN; if (n === n) { r += String.fromCharCode(n); i += 2; } else r += $.toUtf8(s[i]); } return r; };
const request = (method, url, headers, body, f) => { if (url.startsWith("data:") || url.startsWith("blob:")) { const r = inline(url); soon(() => f(r ? { ...r, ok: true } : null)); return 0; } const id = ask(method, url, [...headers].map(([k, v]) => k + ":" + v).join("\n"), body, 1); answers.set(id, r => f(r.status ? r : null)); return id; };
const fetch = (u, o) => new Promise((ok, no) => { const r = new Request(u, o); if (r.signal.aborted) return no(r.signal.reason); const far = afar(r.url), bad = () => no(new TypeError("Failed to fetch")); if (far && r.mode === "same-origin") return bad();
  const id = request(r.method, r.url, r.headers, r["\x01b"], a => { if (far && r.mode === "no-cors") return ok(opaque("opaque")); if (!a) return bad(); const p = respond(a, r); if (!p.redirected || r.redirect === "follow") ok(p); else r.redirect === "error" ? bad() : ok(opaque("opaqueredirect")); }); r.signal.addEventListener("abort", () => { forget(id); no(r.signal.reason); }); });
class XMLHttpRequestUpload extends EventTarget {}
class XMLHttpRequest extends EventTarget { constructor() { super(); O.assign(this, { readyState: 0, status: 0, statusText: "", responseType: "", responseURL: "", timeout: 0, withCredentials: false, upload: new XMLHttpRequestUpload() }); set(this, "\x01h", new Headers()); set(this, "\x01b", ""); set(this, "\x01head", []); set(this, "\x01id", 0); }
  open(method, url) { this["\x01m"] = String(method).toUpperCase(); const u = absolute(String(url)); if (!u) fail("SyntaxError", "Failed to execute 'open' on 'XMLHttpRequest': Invalid URL"); set(this, "\x01u", u); set(this, "\x01h", new Headers()); this.status = 0; this["\x01b"] = ""; this["\x01head"] = []; turn(this, 1); } setRequestHeader(k, v) { if (this.readyState !== 1) fail("InvalidStateError", "The object's state must be OPENED."); this["\x01h"].append(k, v); }
  send(b = null) { if (this.readyState !== 1) fail("InvalidStateError", "The object's state must be OPENED."); const get1 = this["\x01m"] === "GET" || this["\x01m"] === "HEAD", [s, type] = b == null || get1 ? ["", ""] : formBody(b); if (type && !this["\x01h"].has("content-type")) this["\x01h"].set("content-type", type); progress(this, "loadstart", 0); if (this.timeout) set(this, "\x01t", G.setTimeout(() => { this["\x01end"]("timeout"); }, this.timeout));
    this["\x01id"] = request(this["\x01m"], this["\x01u"], this["\x01h"], s, r => { if (!r) return this["\x01end"]("error"); stopTimer(this["\x01t"]); this["\x01id"] = 0; this.status = r.status; this.statusText = r.status === 200 ? "OK" : ""; this.responseURL = r.url; this["\x01head"] = lines(r.head); turn(this, 2); this["\x01b"] = r.body; turn(this, 3); progress(this, "progress", r.body.length); turn(this, 4); progress(this, "load", r.body.length); progress(this, "loadend", r.body.length); }); }
  "\x01end"(why) { stopTimer(this["\x01t"]); const id = this["\x01id"]; if (id) forget(id); this["\x01id"] = 0; this.status = 0; turn(this, 4); progress(this, why, 0); progress(this, "loadend", 0); } abort() { if (this["\x01id"]) this["\x01end"]("abort"); this.readyState = 0; }
  getResponseHeader(k) { const l = this["\x01head"].filter(p => p[0] === low(k)).map(p => p[1]); return l.length ? l.join(", ") : null; } getAllResponseHeaders() { return this["\x01head"].map(p => p[0] + ": " + p[1] + "\r\n").join(""); } overrideMimeType() {}
  get responseText() { return $.utf8(this["\x01b"]); } get responseXML() { return this.readyState === 4 ? new DOMParser().parseFromString(this.responseText, "text/xml") : null; } get response() { const t = this.responseType; if (t === "" || t === "text") return this.responseText; if (this.readyState !== 4 || !this.status) return null; if (t === "json") try { return JSON.parse(this.responseText); } catch (e) { return null; } return t === "arraybuffer" ? kept(this, "\x01ab", () => bytes(this["\x01b"])) : t === "blob" ? raw(this["\x01b"], this.getResponseHeader("content-type") || "") : this.responseXML; } }
on(XMLHttpRequest.prototype, words("abort error load loadend loadstart progress readystatechange timeout")); on(XMLHttpRequestUpload.prototype, words("abort error load loadend loadstart progress timeout")); ["UNSENT", "OPENED", "HEADERS_RECEIVED", "LOADING", "DONE"].forEach((k, i) => { XMLHttpRequest[k] = i; XMLHttpRequest.prototype[k] = i; });
const turn = (x, n) => { x.readyState = n; fire(x, "readystatechange"); }, progress = (x, t, n) => fire(x, t, "ProgressEvent", { lengthComputable: !!n, loaded: n, total: n });
class TextEncoder {
  get encoding() { return "utf-8"; }
  encode(s = "") {
    const a = new Uint8Array(bytes($.toUtf8(String(s))));
    // The engine preserves unpaired UTF-16 surrogates internally. The web API replaces them.
    for (let i = a.indexOf(237); i >= 0; i = a.indexOf(237, i + 1))
      if (a[i+1] >= 160) { a[i] = 239; a[i+1] = 191; a[i+2] = 189; }
    return a;
  }
  encodeInto(s, a) {
    if (!(a instanceof Uint8Array)) throw new TypeError();
    s = String(s);
    let read = 0, written = 0;
    while (read < s.length && written < a.length) {
      const c = s.codePointAt(read), n = c < 128 ? 1 : c < 2048 ? 2 : c < 65536 ? 3 : 4;
      if (written + n > a.length) break;
      written += n; read += n === 4 ? 2 : 1;
    }
    a.set(this.encode(s.slice(0, read)));
    return { read, written };
  }
}
const DECODER = "\x01decoder";
class TextDecoder {
  constructor(name = "utf-8", o = {}) {
    const k = low(name).trim();
    const enc = ["utf-8","utf8","unicode-1-1-utf-8","unicode11utf8","unicode20utf8","x-unicode20utf8"].includes(k) ? "utf-8" :
      ["utf-16","utf-16le","unicode","ucs-2","csunicode","unicodefeff","iso-10646-ucs-2"].includes(k) ? "utf-16le" :
      ["utf-16be","unicodefffe"].includes(k) ? "utf-16be" :
      ["windows-1252","cp1252","x-cp1252","ascii","us-ascii","iso-8859-1","iso8859-1","iso88591","latin1","l1","csisolatin1","iso-ir-100","iso_8859-1","iso_8859-1:1987","ibm819","cp819","ansi_x3.4-1968"].includes(k) ? "windows-1252" : "";
    if (!enc) throw new RangeError("Unsupported text encoding");
    set(this, DECODER, { enc, fatal: !!o?.fatal, ignore: !!o?.ignoreBOM, tail: "", started: false });
  }
  get encoding() { return this[DECODER].enc; }
  get fatal() { return this[DECODER].fatal; }
  get ignoreBOM() { return this[DECODER].ignore; }
  decode(b, o = {}) {
    if (b !== undefined && !(b instanceof ArrayBuffer) && !ArrayBuffer.isView(b)) throw new TypeError();
    const d = this[DECODER], stream = !!o?.stream, s = d.tail + bytesOf(b), size = s.length;
    d.tail = "";
    let i = 0, out = "";
    const bad = () => { if (d.fatal) { d.started = false; throw new TypeError("Invalid encoded text"); } out += "\ufffd"; };
    if (d.enc === "windows-1252") {
      const table = "\u20ac\x81\u201a\u0192\u201e\u2026\u2020\u2021\u02c6\u2030\u0160\u2039\u0152\x8d\u017d\x8f\x90\u2018\u2019\u201c\u201d\u2022\u2013\u2014\u02dc\u2122\u0161\u203a\u0153\x9d\u017e\u0178";
      while (i < size) { const c = s.charCodeAt(i++); out += c >= 128 && c < 160 ? table[c-128] : String.fromCharCode(c); }
      return out;
    }
    if (d.enc === "utf-8") {
      while (i < size) {
        const start = i, c = s.charCodeAt(i++);
        if (c < 128) { out += s[start]; continue; }
        if (c < 194 || c > 244) { bad(); continue; }
        let more = c < 224 ? 1 : c < 240 ? 2 : 3, cp = c & (63 >> more);
        let lo = c === 224 ? 160 : c === 240 ? 144 : 128, hi = c === 237 ? 159 : c === 244 ? 143 : 191;
        while (more && i < size) {
          const x = s.charCodeAt(i);
          if (x < lo || x > hi) break;
          cp = (cp << 6) | (x & 63); more--; i++; lo = 128; hi = 191;
        }
        if (!more) out += String.fromCodePoint(cp);
        else if (stream && i === size) d.tail = s.slice(start);
        else bad();
      }
    } else {
      const le = d.enc === "utf-16le", word = j => s.charCodeAt(j+(le?0:1)) | (s.charCodeAt(j+(le?1:0)) << 8);
      while (i + 1 < size) {
        const c = word(i);
        if (c >= 55296 && c < 56320) {
          if (i + 3 >= size) break;
          const low = word(i+2);
          if (low >= 56320 && low < 57344) { out += String.fromCharCode(c, low); i += 4; continue; }
          bad();
        } else if (c >= 56320 && c < 57344) bad();
        else out += String.fromCharCode(c);
        i += 2;
      }
      if (i < size) { if (stream) d.tail = s.slice(i); else bad(); }
    }
    const first = !d.started;
    d.started = stream && (d.started || out.length > 0);
    return first && !d.ignore && out.charCodeAt(0) === 65279 ? out.slice(1) : out;
  }
}
const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
const btoa = s => { s = String(s); let r = ""; for (let i = 0; i < s.length; i += 3) { const a = s.charCodeAt(i), b = s.charCodeAt(i + 1), c = s.charCodeAt(i + 2); if (a > 255 || b > 255 || c > 255) fail("InvalidCharacterError", "The string to be encoded contains characters outside of the Latin1 range."); r += B64[a >> 2] + B64[(a & 3) << 4 | b >> 4] + (i + 1 < s.length ? B64[(b & 15) << 2 | c >> 6] : "=") + (i + 2 < s.length ? B64[c & 63] : "="); } return r; };
const atob = s => { s = words(s).join(""); if (s.length % 4 === 0) s = s.endsWith("==") ? s.slice(0, -2) : s.endsWith("=") ? s.slice(0, -1) : s; if (s.length % 4 === 1) fail("InvalidCharacterError", "The string to be decoded is not correctly encoded."); let r = "", n = 0, bits = 0; for (const c of s) { const v = B64.indexOf(c); if (v < 0) fail("InvalidCharacterError", "The string to be decoded is not correctly encoded."); n = n << 6 & 0xFFFF | v; bits += 6; if (bits > 7) { bits -= 8; r += String.fromCharCode(n >> bits & 255); } } return r; };
const clone = (v, seen = new Map()) => { if (typeof v === "function" || typeof v === "symbol" || v instanceof Node) fail("DataCloneError", show(v) + " could not be cloned."); if (typeof v !== "object" || v === null) return v; if (seen.has(v)) return seen.get(v); let r; const keep = x => { seen.set(v, x); return x; };
  if (Array.isArray(v)) { r = keep(new Array(v.length)); for (const k of O.keys(v)) r[k] = clone(v[k], seen); } else if (v instanceof Date) r = keep(new Date(v.getTime())); else if (v instanceof Map) { r = keep(new Map()); for (const [k, x] of v) r.set(clone(k, seen), clone(x, seen)); } else if (v instanceof Set) { r = keep(new Set()); for (const x of v) r.add(clone(x, seen)); } else if (v instanceof ArrayBuffer) r = keep(v.slice(0)); else if (ArrayBuffer.isView(v)) r = keep(v.slice()); else if (v instanceof Error) { r = keep(new v.constructor(v.message)); } else { r = keep({}); for (const k of O.keys(v)) r[k] = clone(v[k], seen); } return r; };
all({ MessageChannel, MessagePort, PerformanceObserver, ShadowRoot, IntersectionObserver, ResizeObserver, AbortController, AbortSignal, Headers, Blob, File, FileReader, Request, Response, fetch, XMLHttpRequest, XMLHttpRequestUpload, TextEncoder, TextDecoder, atob, btoa, structuredClone: v => clone(v) });

// --- what dom.fth says ---
let size = $.view(0) + "x" + $.view(1);
const forsaken = (promise, reason) => { if (dispatch(G, new G.PromiseRejectionEvent("unhandledrejection", { cancelable: true, promise, reason }))) $.log(2, "Uncaught (in promise) " + first(reason)); };
if (G.pxjobs) G.pxbad = forsaken;                                            // jsmore.fth
return (what, a, b, c, d, e, f) => { storageTurn++; depth = 1; try {
  switch (what) {
    case 0: return start();                                              // the page is there
    case 1: return next();
    case 2: return ring();
    case 3: return draw();
    case 4: return pointer(a, b, c, d);
    case 5: return tap(a, b);
    case 6: return keyOn(a);
    case 7: return answer(a, b, c, d, e, f);
    case 8: { const s = $.view(0) + "x" + $.view(1); if (s !== size) { size = s; fire(G, "resize", "UIEvent"); } mediaChanged(); return look(); }
    case 9: fire(doc, "scroll", "Event", { bubbles: true }); return look();
    case 10: { const ok = fire(G, "beforeunload", "Event", { cancelable: true }); fire(G, "pagehide", "PageTransitionEvent"); fire(G, "unload"); return ok ? 0 : 1; }
    case 14: contexts[a] = b; return;
    case 15: scriptTrace?.("stopped"); drawing = []; nested = 0; nowEvent = undefined; wake(); if (state !== "complete") step(); return;  // a script was stopped
    case 13: if (spot > 0) { move(-1); return 1; } return 0;             // the button Back
    case 12: return forsaken(a, b);
  } } finally { depth = 0; } };
})
}TEXT
