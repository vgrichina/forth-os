// Browser instances with enough functions to use the shared Forth stack.
module.exports = ({ add, say, hex, WB, linkedBytes, growBytes, tailBytes }) => {
  const leb=n=>n<128?[n]:[128|(n&127),...leb(n>>>7)];
  const section=(id,data)=>[id,...leb(data.length),...data];
  // Append unused functions, leaving all existing indices unchanged.
  function large(bytes) {
    const out=bytes.slice(0,8);
    let i=8;
    function count(){
      let n=0, b, shift=0;
      do{b=bytes[i++];n|=(b&127)<<shift;shift+=7;}while(b&128);
      return n;
    }
    while(i<bytes.length) {
      const id=bytes[i++], size=count(), end=i+size;
      if(id===3||id===10){
        const n=count(), extra=Array(256).fill(id===3?[0]:[3,0,0,11]).flat();
        out.push(...section(id,[...leb(n+256),...bytes.slice(i,end),...extra]));
      }else out.push(...section(id,bytes.slice(i,end)));
      i=end;
    }
    return out;
  }
  function check(src, expected, title){
    const js=add('(()=>{'+src+'})()');
    say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(js)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
      new RegExp('^-1 -1\\s+'+expected+'\\s+-1$'), title);
  }
  const module=bytes=>'new WebAssembly.Module(new Uint8Array(['+large(bytes)+']))';
  // A large, separately compiled function keeps its first local in W15.
  // Compare the nested loads and the state on each trap with the host VM.
  const field=(offset,op=40)=>[32,0,op,0,...leb(offset)];
  const mode=(n,...ops)=>[32,1,65,n,70,4,64,...ops,15,11];
  const record=[0,...Array(2048).fill(1),
    ...mode(1,65,0,...field(4),54,2,0,...field(8)),       // store before trap
    ...mode(2,...field(4),4,127,65,42,5,...field(8),11), // unvisited field
    ...mode(3,...field(4),33,0,...field(8)),              // new pinned local
    ...mode(4,...field(4),40,0,...leb(4096),...field(8),106),
    ...mode(5,...field(1,44),...field(255,41),167,106),   // i8_s and unaligned i64
    ...mode(6,...field(8),46,0,3,...field(12),47,0,0,107),
    ...field(8),40,2,0,...field(12),40,2,0,...field(16),116,106,...field(20),106,11];
  const recordBytes=[0,97,115,109,1,0,0,0,...section(1,[1,96,2,127,127,1,127]),
    ...section(3,[1,0]),...section(5,[1,1,1,1]),
    ...section(7,[2,1,114,0,0,1,109,2,0]),...section(10,[1,...leb(record.length),...record])];
  const recordProbe=`
    const w=new Int32Array(m.buffer), b=new Uint8Array(m.buffer);
    const results=[];
    function probe(p,mode) {
      w[0]=0;
      try { results.push(r(p,mode)); }
      catch(e) { if(!(e instanceof WebAssembly.RuntimeError))throw e;results.push('trap'); }
      results.push(w[0]);
    }
    w[33]=256; w[34]=512; w[35]=640; w[36]=35; w[37]=-123;
    w[66]=789; w[128]=123456; w[160]=-321; w[1088]=45;
    b[129]=234; b[383]=21; b[386]=34; b[515]=89; b[516]=192;
    for(let i=0;i<=6;i++)probe(128,i);
    w[16383]=17;
    for(let i=0;i<=6;i++)probe(65528,i);
    w[34]=65532; probe(128,0);
    w[34]=65533; probe(128,0);
    w[34]=-1; probe(128,0);
    probe(-8,0); probe(-1,5); probe(65536-263,5); probe(65536-262,5);
    return results.join(',');`;
  const oracle=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(recordBytes))).exports;
  const expectedRecord=Function('r','m',recordProbe)(oracle.r,oracle.m);
  check(`const {r,m}=new WebAssembly.Instance(${module(recordBytes)}).exports;`+recordProbe,
    expectedRecord,'pinned fields share bounds across nested loads and preserve traps, branches and prior stores');
  const emptyTypes=[3,96,0,0,96,0,1,127,96,1,127,0];
  const emptyCalls=[0,97,115,109,1,0,0,0,...section(1,emptyTypes),
    ...section(2,[3,1,101,1,104,0,0,1,101,1,114,0,1,1,101,1,97,0,2]),
    ...section(3,[4,1,0,1,1]),...section(7,[4,1,110,0,3,1,116,0,4,1,114,0,5,1,98,0,6]),
    ...section(10,[4,6,0,16,0,65,42,11,4,0,18,0,11,4,0,16,1,11,8,0,65,2,16,2,65,42,11])];
  const emptyTest=add(`(()=>{
    const mod=${module(emptyCalls)};
    let seen=0;
    const make=(h,r=()=>{},a=()=>{})=>new WebAssembly.Instance(mod,{e:{h,r,a}}).exports;
    const empty=()=>{/* comment */};
    const pure=make(empty);
    if(pure.n()!==42 || pure.t()!==undefined || pure.r()!==0 || pure.b()!==42)return false;
    const general=make((x=++seen)=>{}, ()=>{seen+=4;return 9;}, x=>{seen+=x;});
    if(general.n()!==42 || general.t()!==undefined || general.r()!==9 || general.b()!==42 || seen!==8)return false;
    const p=new Proxy(empty,{apply(){seen+=16;}});
    if(make(p).n()!==42 || seen!==24)return false;
    if(make((()=>{seen+=32;}).bind(null)).n()!==42 || seen!==56)return false;
    if(make(async()=>{seen+=64;}).n()!==42 || seen!==120)return false;
    if(make(async()=>{}).n()!==42 || make(function*(){}).n()!==42)return false;
    if(make(empty.bind(null)).n()!==42 || make(function(){}).n()!==42)return false;
    const marker={};
    try{make(()=>{throw marker;}).n();return false;}catch(e){if(e!==marker)return false;}
    try{make(({x})=>{}).n();return false;}catch(e){if(!(e instanceof TypeError))return false;}
    if(make(()=>{seen+=pure.n();}).n()!==42 || seen!==162)return false;
    globalThis.emptyWasmAfterGC=()=>{
      if(pure.t()!==undefined || general.r()!==9 || seen!==166)return -1;
      return pure.n();
    };
    return pure.n()===42;
  })()`);
  const afterGC=add('emptyWasmAfterGC()');
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(emptyTest)} FILE# PB @ SCRIPT> . S" COLLECT" PB @ GIVE ${hex(afterGC)} FILE# PB @ SCRIPT> . S" WB-CALLBACKS @ U." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 42\s+-1 10$/, 'Wasm skips only proven empty zero-argument void imports and retains instance bindings across collection');
  const indirectEmpty=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,0,0,96,1,127,1,127,96,1,127,0]),
    ...section(2,[2,1,101,1,104,0,0,1,101,1,106,0,0]),...section(3,[2,1,2]),
    ...section(4,[1,112,0,2]),...section(7,[2,1,105,0,2,1,116,0,3]),
    ...section(9,[1,0,65,0,11,2,0,1]),
    ...section(10,[2,9,0,32,0,17,0,0,65,42,11,7,0,32,0,19,0,0,11])];
  check(`
    let calls=0;
    const {i,t}=new WebAssembly.Instance(${module(indirectEmpty)},{e:{h:()=>{},j:()=>{calls++;}}}).exports;
    if(i(0)!==42 || i(1)!==42 || t(0)!==undefined || t(1)!==undefined || calls!==2)return false;
    try{t(2);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return i(0)===42 && calls===2;`, 'true',
    'compiled indirect calls to empty imports preserve lookup, tail returns and traps');
  const child=[0,...Array(8300).fill(1),32,0,65,1,106,11];
  const caller=[0,32,0,16,2,16,0,65,1,106,11];
  const nested=[0,97,115,109,1,0,0,0,...section(1,[1,96,1,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[2,0,0]),...section(7,[1,3,114,117,110,0,1]),
    ...section(10,[2,...leb(caller.length),...caller,...leb(child.length),...child])];
  check(`
    const mod=${module(nested)}, marker=new RangeError('host');
    const a=new WebAssembly.Instance(mod,{e:{h(x){
      if(x===4)throw marker;
      return x<40?a.run(40):x*2;
    }}}).exports;
    const b=new WebAssembly.Instance(mod,{e:{h:x=>x-1}}).exports;
    if(a.run(2)!==84 || b.run(2)!==3)return false;
    try{a.run(3);return false;}catch(e){if(e!==marker)return false;}
    return a.run(40)===83;`, 'true', 'Forth caller resumes across code growth, reentry, distinct imports and a host exception');
  check(`
    const a=new WebAssembly.Instance(${module(linkedBytes)}).exports;
    try{a.run(1,65532,1);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return a.run(1,65531,20);`, '42', 'Forth stack traps on a native bounds failure and recovers');
  check(`
    const a=new WebAssembly.Instance(${module(growBytes)}).exports;
    const n=a.run();try{a.run();return false;}catch(e){return n===132 && e instanceof WebAssembly.RuntimeError;}`,
    'true','Forth stack grows memory, initializes and drops data, and calls through a table');
  const tails=add(`new WebAssembly.Instance(${module(tailBytes)}).exports.run(2000)`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(tails)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ F90 U< . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+42\s+-1 0 0$/, 'native direct and indirect tail calls reuse one frame across safe points');
  // Consume most of a shared interval in a loop, then recurse past the
  // private 64-call limit. A child can suspend at its own loop header.
  const nestedLoop=[1,1,127,65,...leb(271),33,1,3,64,
    32,1,65,1,107,34,1,13,0,11,32,0,69,4,64,65,42,15,11,
    32,0,65,1,107,16,0,65,1,106,11];
  const deep=[0,97,115,109,1,0,0,0,...section(1,[1,96,1,127,1,127]),
    ...section(3,[1,0]),...section(7,[1,1,97,0,0]),
    ...section(10,[1,...leb(nestedLoop.length),...nestedLoop])];
  check(`const {a}=new WebAssembly.Instance(${module(deep)}).exports;
    if(a(193)!==235 || a(300)!==342 || a(0)!==42)return false;
    try{a(1024);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return a(65)===107;`, 'true',
    'loop allowance spans calls, deep recursion traps and the next export recovers');
  const plain=deep.slice();
  const at=plain.length-nestedLoop.length;
  plain[at+4]=0x81; plain[at+5]=0; // one iteration per child, same LEB size
  check(`const {a}=new WebAssembly.Instance(${module(plain)}).exports;
    return a(0)===42 && a(64)===106 && a(65)===107 && a(193)===235 && a(256)===298 && a(1023)===1065;`, 'true',
    'native calls cross the private stack limit with a partial budget');
  // These tests require an actual call frame. Pad the body past the
  // leaf inliner's byte limit while keeping it eligible for AOT.
  const framePad=Array(128).fill(1);
  const framed=(type,...code)=>[...leb(code.length+11+framePad.length),
    1,1,type,...framePad,2,64,32,0,33,1,11,...code,11];
  // Keep a live high half around a compiled callee and an indirect JS
  // import. A duplicate type denotes the same signature. The last body
  // tail-calls the JS import, discarding its own activation.
  const mixed=[0,97,115,109,1,0,0,0,...section(1,[2,96,1,126,1,126,96,1,126,1,126]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[3,0,0,0]),...section(4,[1,112,0,1]),
    ...section(7,[2,1,97,0,2,1,98,0,3]),...section(9,[1,0,65,0,11,1,0]),
    ...section(10,[3,...framed(126,32,1,66,1,124),14,0,32,0,32,0,16,1,65,0,17,1,0,124,11,6,0,32,0,18,0,11])];
  const wide=add(`(()=>{
    const {a,b}=new WebAssembly.Instance(${module(mixed)},{e:{h:x=>x+2n}}).exports;
    return a(8589934593n)===17179869189n && b(8589934593n)===8589934595n;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(wide)} FILE# PB @ SCRIPT> . S" WB-RUNS @ . WB-HOSTS @ . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 3 2 0$/, 'compiled i64 calls preserve the high half across direct, indirect and tail calls');
  const withLocals=(...code)=>[...leb(code.length+1),...code,11];
  const body=(...code)=>withLocals(0,...code);
  // Use every scalar operand register. The cache preload overwrites
  // X13 after the spill. Both arguments and all thirteen live values
  // need their high halves on cold and hot calls.
  const pressure=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,0,0,96,2,126,126,1,126,96,1,126,1,126]),
    ...section(3,[3,1,2,1]),...section(7,[1,1,114,0,2]),
    ...section(10,[3,...body(...framePad,32,0,32,1,125),
      ...body(...framePad,32,0,66,3,124),
      ...body(...Array(13).fill([32,0]).flat(),32,0,32,1,16,0,32,0,16,1,...Array(14).fill(124))])];
  const registerCalls=add(`(()=>{
    const r=new WebAssembly.Instance(${module(pressure)}).exports.r;
    return r(4294967297n,-17179869185n)===81604378643n &&
      r(-8589934592n,21474836487n)===-150323855364n;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(registerCalls)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 2 U< . WB-CALLS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'full operand stack keeps i64 arguments and live values through cold and hot calls');
  // The two modules call a different body at function index zero.
  // Leave that cache entry untouched while another module uses index one
  // for 254 more bindings. The high byte of a lookup tag must wrap safely.
  const rebinding=(delta,slot)=>[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,126,1,126]),...section(3,[3,0,0,0]),
    ...section(7,[1,1,97,0,2]),
    ...section(10,[3,...framed(126,32,1,66,delta,124),...framed(126,32,1,66,7,124),
      ...body(32,0,16,slot,16,slot)])];
  const generationTest=add(`(()=>{
    const a=new WebAssembly.Instance(${module(rebinding(1,0))}).exports.a;
    const b=new WebAssembly.Instance(${module(rebinding(3,0))}).exports.a;
    const other=new WebAssembly.Instance(${module(rebinding(5,1))}).exports.a;
    const other2=new WebAssembly.Instance(${module(rebinding(9,1))}).exports.a;
    a(0n); b(0n); other(0n); other2(0n);
    for(let pass=0;pass<3;pass++){
      if(a(10n)!==12n)return false;
      for(let t=0;t<254;t++)if((t&1?other2(0n):other(0n))!==14n)return false;
      if(b(20n)!==26n)return false;
    }
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(generationTest)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 500 U< . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'compiled target cache is private to the binding through tag wraparound');
  const stableWarm=add(`(()=>{
    const m=${module(rebinding(4,0))};
    window.__a=new WebAssembly.Instance(m).exports.a;
    window.__b=new WebAssembly.Instance(m).exports.a;
    return window.__a(1n)===9n && window.__b(2n)===10n;
  })()`);
  const stableLoop=add(`(()=>{
    for(let i=0;i<20;i++)if(window.__a(BigInt(i))!==BigInt(i+8)||window.__b(BigInt(i))!==BigInt(i+8))return false;
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(stableWarm)} FILE# PB @ SCRIPT> . S" HEX GC-FINISH" PB @ GIVE`,
    /^-1 -1\s+true\s+-1$/, 'warm sibling Wasm instances before checking target cache reuse');
  say(`${hex(stableLoop)} FILE# PB @ SCRIPT> . S" HEX WB-CTX 0AC + @ U." PB @ GIVE ${hex(stableLoop)} FILE# PB @ SCRIPT> . S" HEX WB-CTX 0AC + @ U. WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^true\s+-1 ([0-9A-F]+)\s+true\s+-1 \1 0$/, 'repeated calls and sibling instances of one module keep the target cache warm');
  // IDs 0 and 1025 share the first bucket and 1023 uses the last.
  // A primary miss must compare the full key before entering either word.
  const collisionTypes=Array(1027).fill(0),collisionBodies=Array(1027).fill(body());
  for(const [id,delta] of [[0,3],[1025,7],[1023,5]]){
    collisionTypes[id]=1;
    collisionBodies[id]=body(...framePad,32,0,66,delta,124);
  }
  collisionTypes[1026]=1;
  collisionBodies[1026]=body(32,0,...[0,1025,1023,0,1025].flatMap(i=>[16,...leb(i)]));
  const collisions=[0,97,115,109,1,0,0,0,...section(1,[2,96,0,0,96,1,126,1,126]),
    ...section(3,[...leb(1027),...collisionTypes]),...section(7,[1,1,114,0,...leb(1026)]),
    ...section(10,[...leb(1027),...collisionBodies.flat()])];
  const cacheCalls=add(`(()=>{
    const r=new WebAssembly.Instance(${module(collisions)}).exports.r;
    for(let i=0;i<100;i++)if(r(BigInt(i))!==BigInt(i+25))return false;
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(cacheCalls)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 1E0 U< . WB-CALLS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'direct calls distinguish colliding targets and reach the final bucket');
  const hostCalls=[0,97,115,109,1,0,0,0,
    ...section(1,[2,96,2,127,127,1,127,96,1,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[2,1,1]),
    ...section(5,[1,1,1,3]),...section(7,[3,1,109,2,0,1,102,0,1,1,116,0,2]),
    ...section(10,[2,...body(32,0,65,3,16,0,65,0,40,2,...leb(65536),106),
      ...body(32,0,65,3,18,0)])];
  const callback=add(`(()=>{
    const marker=new RangeError('coercion');
    const e=new WebAssembly.Instance(${module(hostCalls)},{e:{h(a,b){
      if(a===7){e.m.grow(1);new Int32Array(e.m.buffer)[16384]=32;}
      if(a===-2)return {valueOf(){throw marker;}};
      if(a===-3)return {valueOf(){return e.t(20);}};
      return 4294967296+a+b;
    }}}).exports;
    if(e.f(7)!==42 || e.t(-6)!==-3 || e.f(-3)!==55)return false;
    try{e.t(-2);return false;}catch(err){if(err!==marker)return false;}
    return e.f(1)===36;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(callback)} FILE# PB @ SCRIPT> . S" WB-CALLBACKS @ . WB-HOSTS @ . WB-ENTRIES @ . WB-KEPT @ 1 4 WITHIN ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 6 6 4 -1$/, 'reuse ordinary import frames, rebind after growth and reentry, and propagate conversion errors');
  // An i32 spill lives on the caller, even when its import enters a nested
  // export. Exercise void and value signatures with a live operand below
  // the arguments, exception unwinding, and a subsequent successful call.
  const packedImports=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,4,127,127,127,127,1,127,96,1,127,0,96,1,127,1,127]),
    ...section(2,[2,1,101,1,104,0,0,1,101,1,118,0,1]),
    ...section(3,[1,2]),...section(7,[1,1,114,0,2]),
    ...section(10,[1,...body(65,9,32,0,65,2,65,125,65,5,16,0,32,0,16,1,106)])];
  const packedImportCall=add(`(()=>{
    const log=[], marker={};
    const {r}=new WebAssembly.Instance(${module(packedImports)},{e:{
      h(a,b,c,d){if(b!==2||c!==-3||d!==5)throw Error('arguments');
        if(a===3)throw marker;return a===0?r(11):a+b+c+d},
      v(x){log.push(x)}
    }}).exports;
    if(r(0)!==33)return false;
    try{r(3);return false}catch(e){if(e!==marker)return false}
    return r(-4)===9 && log.join()==="11,0,-4";
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(packedImportCall)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1$/, 'direct imports read packed i32 arguments through reentry, void returns and exceptions');
  const forceImportGC = add(`HEX : DURING-IMPORT 1 WANT-GC ! COLLECT SWEEP-ALL UNDEF ;
    S" collectInsideImport" 0 ' DURING-IMPORT JS-GLOBAL METHOD`);
  const collectedImport = add(`(()=>{
    const sentinel={};
    let observed=[];
    const {r}=new WebAssembly.Instance(${module(packedImports)},{e:{
      h(a,b,c,d){
        if(b!==2 || c!==-3 || d!==5)throw Error('packed arguments');
        if(a===1)collectInsideImport();
        if(a===2)return {valueOf(){collectInsideImport();return r(5)}};
        if(a===3)return {valueOf(){collectInsideImport();throw sentinel}};
        return a+b+c+d;
      },
      v(n){
        if(n===-2147483648)collectInsideImport();
        observed.push(n);
      }
    }}).exports;
    if(r(1)!==14 || r(2)!==27)return false;
    try{r(3);return false;}catch(e){if(e!==sentinel)return false;}
    return r(-2147483648)===-2147483635 && observed.join()==="1,5,2,-2147483648";
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(forceImportGC)} FILE# PB @ GIVE ${hex(collectedImport)} FILE# PB @ SCRIPT> . S" WB-CALLBACKS @ . GC-ALL @ 0<> ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 9 -1$/, 'packed imports resume after collection during JS, return conversion, and reentry');
  // Both imports have no parameters. The first one leaves an operand
  // live, the second leaves two. Reload memory after a nested callback.
  const zeroImports=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,0,1,127,96,0,0,96,1,127,1,127]),
    ...section(2,[2,1,101,1,104,0,0,1,101,1,118,0,1]),
    ...section(3,[1,2]),...section(5,[1,1,1,2]),
    ...section(7,[2,1,114,0,2,1,109,2,0]),
    ...section(10,[1,...body(32,0,16,0,16,1,106,65,0,40,2,0,106)])];
  const zeroImportCalls=add(`(()=>{
    let turn=0, voids=0;
    const marker={};
    const {r,m}=new WebAssembly.Instance(${module(zeroImports)},{e:{
      h(){
        if(++turn===1)return r(5);
        if(turn===3)throw marker;
        if(turn===4)return {valueOf(){collectInsideImport();return 7}};
        return 3;
      },
      v(){
        if(++voids===1){
          m.grow(1);
          new Int32Array(m.buffer)[0]=20;
        }
        if(voids===2)collectInsideImport();
        if(voids===4)throw marker;
      }
    }}).exports;
    if(r(4)!==52)return false;
    try{r(2);return false}catch(err){if(err!==marker)return false}
    if(r(1)!==28)return false;
    try{r(9);return false}catch(err){if(err!==marker)return false}
    return r(-7)===16 && turn===6 && voids===5;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(forceImportGC)} FILE# PB @ GIVE ${hex(zeroImportCalls)} FILE# PB @ SCRIPT> . S" WB-CALLBACKS @ . GC-ALL @ 0<> ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 B -1$/, 'zero-argument callbacks keep operands through growth, reentry, collection and throws');
  // A parameterized adapter builds reordered arguments for its only
  // call. The enclosing expression keeps an operand live across the call.
  const adapter=[0,97,115,109,1,0,0,0,
    ...section(1,[2,96,4,127,127,127,127,1,127,96,3,127,127,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[2,1,1]),
    ...section(7,[1,1,114,0,2]),...section(10,[2,
      ...body(32,2,32,0,32,2,65,9,16,0),
      ...body(32,1,32,0,32,1,32,2,16,1,106)])];
  const adapterCall=add(`(()=>{
    let args=[];
    const {r}=new WebAssembly.Instance(${module(adapter)},{e:{h(...a){args=a;return 13;}}}).exports;
    return r(7,20,31)===33 && args.join(',')==='31,7,31,9';
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(adapterCall)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0$/, 'folding a parameterized adapter preserves argument order and live caller values');

  // Inline a leaf inside a small helper, then resume the outer body with
  // its own local mapping. A nested out-of-bounds load must still trap.
  const nestedLeaf=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,127,1,127]),...section(3,[3,0,0,0]),
    ...section(5,[1,1,1,1]),...section(7,[2,1,114,0,2,1,109,2,0]),
    ...section(10,[3,...body(32,0,69,4,64,65,11,15,11,32,0,40,2,0),
      ...body(32,0,65,1,0x46,4,64,65,21,15,11,32,0,16,0,32,0,106),
      ...body(3,64,11,32,0,16,1,65,5,106)])];
  const nestedLeafCall=add(`(()=>{
    const {r,m}=new WebAssembly.Instance(${module(nestedLeaf)}).exports;
    new Uint32Array(m.buffer)[1]=33;
    if(r(0)!==16 || r(1)!==26 || r(4)!==42)return false;
    try{r(65534);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return r(4)===42;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(nestedLeafCall)} FILE# PB @ SCRIPT> . S" WB-LEAVES @ . WB-CHAINS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'nested leaf and its guards inline without losing locals or bounds traps');

  // Inline a fallthrough if in a leaf. Calls with an occupied destination
  // still skip the store, and a bounds trap leaves earlier results intact.
  const guardedStore=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,2,127,127,0]),...section(3,[2,0,0]),
    ...section(5,[1,1,1,1]),...section(7,[2,1,114,0,1,1,109,2,0]),
    ...section(10,[2,...body(32,0,40,2,32,69,4,64,32,0,32,1,54,2,32,11),
      ...body(3,64,11,32,0,32,1,16,0)])];
  const guardedStoreCall=add(`(()=>{
    const {r,m}=new WebAssembly.Instance(${module(guardedStore)}).exports;
    const words=new Uint32Array(m.buffer);
    r(0,42);r(0,7);r(4,13);
    if(words[8]!==42 || words[9]!==13)return false;
    try{r(65504,8);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    r(8,26);
    return words[8]===42 && words[9]===13 && words[10]===26;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(guardedStoreCall)} FILE# PB @ SCRIPT> . S" WB-LEAVES @ . WB-CHAINS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'leaf guard conditionally stores and preserves native bounds checks');

  // The guard returns the instance's current global. Its cold path still
  // forwards the other global and literal to the original imported target.
  const guardedAdapter=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,2,127,127,1,127,96,0,1,127,96,1,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[2,1,2]),
    ...section(6,[2,127,1,65,0,11,127,0,65,7,11]),
    ...section(7,[1,1,114,0,2]),...section(10,[2,
      ...body(35,0,4,64,35,0,15,11,35,1,65,1,16,0),
      ...body(3,64,11,32,0,36,0,65,5,16,1,106)])];
  const guardedAdapterCall=add(`(()=>{
    const mod=${module(guardedAdapter)};
    let calls=0;
    const make=()=>new WebAssembly.Instance(mod,{e:{h(a,b){
      calls++;return a*10+b;
    }}}).exports.r;
    const a=make(), b=make();
    return a(9)===14 && b(0)===76 && a(42)===47 &&
      b(12)===17 && a(0)===76 && calls===2;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(guardedAdapterCall)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ . WB-HOSTS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 2$/, 'guarded adapters use instance globals and dispatch the original cold call');

  // A typed block and if use identical register slots for both arms.
  // The then arm contains a memory access and a nested void early return.
  const typedLeaf=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,127,1,127]),...section(3,[2,0,0]),
    ...section(5,[1,1,1,1]),...section(7,[2,1,114,0,1,1,109,2,0]),
    ...section(10,[2,
      ...body(2,127,32,0,65,0,0x4E,4,127,
        32,0,69,4,64,65,7,15,11,32,0,40,2,0,5,65,9,11,11),
      ...body(3,64,11,65,3,32,0,16,0,106)])];
  const typedLeafCall=add(`(()=>{
    const {r,m}=new WebAssembly.Instance(${module(typedLeaf)}).exports;
    new Uint32Array(m.buffer)[1]=39;
    if(r(-1)!==12 || r(0)!==10 || r(4)!==42)return false;
    try{r(65534);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return r(4)===42;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(typedLeafCall)} FILE# PB @ SCRIPT> . S" WB-LEAVES @ . WB-CHAINS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'typed leaf blocks inline both branches, nested return and bounds traps');

  // Inline a helper's fast arm and leave its slow native call intact.
  // The call yields through a JS import, once throwing and once reentering.
  const outlinedLeaf=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,127,1,127]),...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[4,0,0,0,0]),...section(7,[1,1,114,0,4]),
    ...section(10,[4,
      ...body(3,64,11,32,0,16,0),
      ...body(32,0,65,42,0x48,4,127,32,0,5,32,0,16,1,11),
      ...body(32,0,16,2),
      ...body(3,64,11,65,5,32,0,16,3,106)])];
  const outlinedLeafCall=add(`(()=>{
    let calls=0;
    const fail={};
    const {r}=new WebAssembly.Instance(${module(outlinedLeaf)},{e:{h(x){
      calls++;if(x===90)throw fail;
      return x===99?r(7):x+1;
    }}}).exports;
    if(r(31)!==36 || calls!==0)return false;
    if(r(42)!==48 || calls!==1)return false;
    try{r(90);return false;}catch(e){if(e!==fail)return false;}
    return r(99)===17 && r(31)===36 && calls===3;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(outlinedLeafCall)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ . WB-HOSTS @ . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 2 3 0$/, 'outlined leaf calls preserve caller operands through exceptions and reentry');

  // A wrapper keeps a computed local across an unconditional call, while
  // its caller already has a value on the stack. Only the target needs
  // a separate frame. Check both stacks across a throw and reentry.
  const wrapper=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,127,1,127]),...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[3,0,0,0]),...section(7,[1,1,114,0,3]),
    ...section(10,[3,
      ...body(3,64,11,32,0,16,0),
      ...withLocals(1,1,127,32,0,65,3,108,33,1,32,0,16,1,32,1,106),
      ...body(3,64,11,65,5,32,0,16,2,106)])];
  const wrapperCall=add(`(()=>{
    const fail={}, seen=[];
    const {r}=new WebAssembly.Instance(${module(wrapper)},{e:{h(x){
      seen.push(x);
      if(x===90)throw fail;
      return x===99?r(7):x+1;
    }}}).exports;
    if(r(31)!==130 || r(42)!==174)return false;
    try{r(90);return false;}catch(e){if(e!==fail)return false;}
    return r(99)===336 && r(31)===130 && seen.join(',')==='31,42,90,99,7,31';
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(wrapperCall)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ . WB-HOSTS @ . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 5 6 0$/, 'an inlined wrapper resumes with its local and caller operands intact');

  // The larger inliner can take a few calls to this scalar helper.
  // Once their native code fills the budget, later calls need real frames.
  const widePad=Array(30).fill([65,1,106]).flat();
  const budgetLeaf=[0,97,115,109,1,0,0,0,
    ...section(1,[1,96,1,127,1,127]),...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[2,0,0]),...section(7,[1,1,114,0,2]),
    ...section(10,[2,
      ...body(32,0,69,4,64,32,0,16,0,15,11,32,0,...widePad),
      ...body(3,64,11,65,0,...Array(16).fill([32,0,16,1,106]).flat())])];
  const budgetLeafCall=add(`(()=>{
    let calls=0;
    const {r}=new WebAssembly.Instance(${module(budgetLeaf)},{e:{h(x){
      calls++; if(x!==0)throw 'bad argument';return 2;
    }}}).exports;
    return r(7)===592 && r(0)===32 && calls===16 && r(8)===608;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(budgetLeafCall)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 0 > . WB-CHAINS @ 30 U< . WB-HOSTS @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 -1 10$/, 'larger leaf inlining uses a byte budget and preserves outlined calls after fallback');

  // Both recursive targets compile to chain words. Change the target while
  // the chain is suspended in a host callback, then exercise null and type
  // mismatches through the same indirect site.
  const chainTable=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,1,127,1,127,96,1,127,1,127,96,0,0]),
    ...section(2,[1,1,101,1,104,0,2]), ...section(3,[4,0,0,0,2]),
    ...section(4,[1,112,0,4]),
    ...section(7,[2,1,114,0,1,1,116,1,0]),
    ...section(9,[1,0,65,0,11,4,2,1,3,4]),
    ...section(10,[4,
      ...body(32,0,69,4,64,65,42,15,11,32,0,65,1,107,65,0,19,1,0),
      ...body(32,0,69,4,64,65,20,15,11,32,0,65,1,107,18,1),
      ...body(16,0,32,0,18,1),
      ...body()])];
  const chainTableTest=add(`(()=>{
    let called=0;
    const {r,t}=new WebAssembly.Instance(${module(chainTable)},{e:{h(){
      called++; t.set(0,t.get(1));
    }}}).exports;
    if(r(4097)!==20 || r(4096)!==42)return false;
    t.set(0,t.get(2));
    if(r(4097)!==42 || called!==1 || r(4097)!==42 || called!==1)return false;
    for(const target of [null,t.get(3)]) {
      t.set(0,target);
      try{r(4097);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    }
    t.set(0,t.get(1));
    return r(4097)===42 && called===1;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(chainTableTest)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 3000 U< . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 0 0$/, 'native tail chains revalidate replaced, null and mismatched targets after suspension');
  // A host callback replaces the table entry between two calls. The
  // second type is an alias for the first, even at native call sites.
  const liveTable=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,1,127,1,127,96,1,127,1,127,96,0,0]),
    ...section(2,[1,1,101,1,104,0,2]),...section(3,[6,0,0,0,0,0,2]),
    ...section(4,[1,112,0,4]),...section(7,[5,1,116,1,0,1,97,0,3,1,98,0,4,1,99,0,5,1,100,0,6]),
    ...section(9,[1,0,65,0,11,4,1,1,2,6]),...section(10,[6,
      ...body(32,0,65,1,106),...body(32,0,65,2,106),
      ...body(32,0,65,0,17,1,0,16,0,65,0,17,1,0),
      ...body(32,0,65,0,19,1,0),...body(32,0,16,4,65,12,106),...body()])];
  const liveTest=add(`(()=>{
    const {a,b,c,d,t}=new WebAssembly.Instance(${module(liveTable)},{e:{h(){t.set(0,t.get(2))}}}).exports;
    if(a(7)!==10||a(7)!==11||b(7)!==9||c(7)!==21)return false;
    d();
    for(const target of [null,t.get(3)]) {
      t.set(0,target);
      for(const f of [a,b,c]) {
        try{f(7);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
      }
    }
    t.set(0,t.get(1));
    return c(9)===22 && a(9)===12;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(liveTest)} FILE# PB @ SCRIPT> . S" WB-LEAVES @ 5 > . WB-HOSTS @ . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 3 0$/, 'native indirect calls see table changes, reject mismatched and null targets and return through a tail leaf');
  const direct=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,1,127,1,127,96,1,127,0,96,0,1,127]),
    ...section(2,[1,1,101,1,109,2,1,1,3]),...section(3,[3,0,1,2]),
    ...section(6,[1,127,1,65,0,11]),...section(7,[3,1,114,0,0,1,115,0,1,1,99,0,2]),
    ...section(10,[3,...body(35,0,65,1,106,36,0,32,0,40,2,0),
      ...body(32,0,36,0),...body(35,0)])];
  const directTest=add(`(()=>{
    const mod=${module(direct)},m=new WebAssembly.Memory({initial:1,maximum:3});
    const a=new WebAssembly.Instance(mod,{e:{m}}).exports;
    const b=new WebAssembly.Instance(mod,{e:{m}}).exports;
    new Int32Array(m.buffer)[0]=42;
    if(a.r(0)!==42 || b.r(0)!==42 || a.r(0,1)!==42)return false;
    try{a.r(65536);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    if(a.c()!==3 || b.c()!==1)return false;
    m.grow(1);
    new Int32Array(m.buffer)[16384]=-17;
    if(a.r(65536)!==-17 || b.r(65536)!==-17 || a.r()!==42)return false;
    if(a.s(11)!==undefined || a.s(12)!==undefined || a.c()!==12)return false;
    const v={valueOf(){a.s(99);return 0}};
    return a.r(v)===42 && a.c()===100 && b.c()===2;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(directTest)} FILE# PB @ SCRIPT> . S" WB-DIRECTS @ 8 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 0$/, 'native integer exports share grown memory, isolate globals and trap exactly once');
  // One parameter, 64 narrow locals and 63 wide locals. Keep the last
  // slots of both banks live across a child call and reuse the frame.
  const manyLocals=[2,64,127,63,126,
    32,0,33,127,32,0,167,33,64,32,0,16,0,32,127,124,32,64,173,124,11];
  const banks=[0,97,115,109,1,0,0,0,...section(1,[1,96,1,126,1,126]),
    ...section(3,[2,0,0]),...section(7,[1,1,97,0,1]),
    ...section(10,[2,...framed(126,32,1,66,1,124),...leb(manyLocals.length),...manyLocals])];
  const bankTest=add(`(()=>{
    const {a}=new WebAssembly.Instance(${module(banks)}).exports;
    for(const x of [8589934591n,0n,-1n,1234n])
      if(a(x)!==2n*x+BigInt.asUintN(32,x)+1n)return false;
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(bankTest)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 0 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 0$/, 'separate words pack 64 narrow and 64 wide locals without overlapping');
  const wideGlobals=[0,97,115,109,1,0,0,0,...section(1,[1,96,1,126,1,126]),
    ...section(3,[2,0,0]),...section(6,[1,126,1,66,0,11]),
    ...section(7,[1,1,97,0,1]),...section(10,[2,
      ...framed(126,35,0,32,1,124,36,0,35,0),
      ...body(32,0,16,0)])];
  const twoInstances=add(`(()=>{
    const m=${module(wideGlobals)};
    const a=new WebAssembly.Instance(m).exports.a;
    const b=new WebAssembly.Instance(m).exports.a;
    return a(8589934591n)===8589934591n && b(-5n)===-5n &&
      a(2n)===8589934593n && b(4n)===-1n && a(0n)===8589934593n;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(twoInstances)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 0 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 0$/, 'native call chain resolves wide global slots for each instance');
  const chain=[0,97,115,109,1,0,0,0,...section(1,[2,96,1,126,1,126,96,1,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[5,1,0,0,0,0]),
    ...section(7,[1,1,97,0,5]),...section(10,[5,
      ...framed(127,32,1,65,1,106),
      ...body(32,0,32,0,167,16,1,173,124),
      ...body(32,0,66,7,124,16,0),
      ...body(32,0,16,3,16,2,66,2,126),
      ...body(32,0,16,4,16,2)])];
  const chainTest=add(`(()=>{
    let n=0;
    const {a}=new WebAssembly.Instance(${module(chain)},{e:{h(x){
      n++;if(x===10n)throw 33;
      if(x===11n)return a(1n);
      return x+1n;
    }}}).exports;
    const step=x=>x+BigInt.asUintN(32,x+1n);
    const ref=x=>step(2n*step(x+8n));
    if(a(1n)!==ref(1n)||a(8589934593n)!==ref(8589934593n))return false;
    try{a(3n);return false;}catch(e){if(e!==33)return false;}
    if(a(4n)!==step(2n*step(ref(1n))))return false;
    return a(4294967287n)===ref(4294967287n) && n===6;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(chainTest)} FILE# PB @ SCRIPT> . S" WB-CHAINS @ 0 > . WB-LEAVES @ 0 > . WB-HOSTS @ . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 -1 6 0$/, 'ARM64 call chains resume after a nested import, exception and reentry');
  const parentBody=[0,32,0,65,4,106,32,0,16,2,106,32,0,40,2,0,106,11];
  const growChild=[0,32,0,16,0,65,1,106,11];
  const parentModule=[0,97,115,109,1,0,0,0,...section(1,[1,96,1,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),...section(3,[2,0,0]),...section(5,[1,1,1,2]),
    ...section(7,[2,1,97,0,1,1,109,2,0]),
    ...section(10,[2,...leb(parentBody.length),...parentBody,...leb(growChild.length),...growChild])];
  check(`
    let calls=0;
    const a=new WebAssembly.Instance(${module(parentModule)},{e:{h(x){
      calls++;
      if(x===65536){a.m.grow(1);new Uint32Array(a.m.buffer)[16384]=20;}
      return 7;
    }}}).exports;
    new Uint32Array(a.m.buffer)[0]=30;
    if(a.a(65536)!==65568)return false;
    try{a.a(131072);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return a.a(0)===42 && calls===3;`, 'true',
    'a native ancestor resumes with live operands and new memory, traps, and recovers');
  // A loop can have two compiled entries. Call a directly, then via b's
  // call_indirect, and finally directly again. The chain must not consume
  // a's resumable handle as a bounded leaf, or overwrite the direct entry.
  const dualFunctions=[...section(3,[2,0,0]),...section(4,[1,112,0,1])];
  const dualCode=f=>[
    ...section(7,[3,1,97,0,0,1,98,0,1,1,109,2,0]),
    ...section(9,[1,0,65,0,11,1,0]),
    ...section(10,[2,...leb(f.length),...f,...body(32,0,32,1,65,0,17,0,0)])];
  // Fill the end of memory, copy it to the front and return memory.size,
  // including after growth.
  const copyTail=[0,3,64,11,32,0,65,42,32,1,252,11,0,
    65,0,32,0,32,1,252,10,0,0,63,0,11];
  const sizes=[0,97,115,109,1,0,0,0,...section(1,[1,96,2,127,127,1,127]),
    ...dualFunctions,...section(5,[1,1,1,2]),...dualCode(copyTail)];
  const bulkTest=add(`(()=>{
    const mod=${module(sizes)};
    const {a,b,m}=new WebAssembly.Instance(mod).exports;
    if(a(65520,16)!==1 || new Uint8Array(m.buffer)[15]!==42)return false;
    m.grow(1);
    const v=new Uint8Array(m.buffer);
    for(const f of [a,b,b]) {
      v[0]=v[131071]=0;
      if(f(131056,16)!==2 || v[0]!==42 || v[131071]!==42)return false;
    }
    v[131071]=17;
    for(const p of [131057,-1]){
      for(const f of [a,b])try{f(p,16);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    }
    const other=new WebAssembly.Instance(mod).exports;
    return other.a(0,1)===1 && new Uint8Array(other.m.buffer)[0]===42 &&
      v[131071]===17 && a(131072,0)===2;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(bulkTest)} FILE# PB @ SCRIPT> . S" WB-DIRECTS @ 0 > . WB-CHAINS @ 0 > . WB-RUNS @ 0 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 -1 -1 0$/, 'native bulk copies and memory.size track the current memory after growth');
  // A direct loop and the same loop entered via the table. Write when
  // value != 0, read back a word, and for value == 1 also read byte 4.
  // This mixes the indexed word and ordinary offset trap branches.
  const cell=[0,3,64,11,32,1,4,64,32,0,32,1,54,2,0,11,
    32,0,40,2,0,32,1,65,1,70,4,64,32,0,45,0,4,26,11,11];
  const indexed=[0,97,115,109,1,0,0,0,...section(1,[1,96,2,127,127,1,127]),
    ...dualFunctions,...section(5,[1,1,0,2]),...dualCode(cell)];
  const indexedTest=add(`(()=>{
    const {a,b,m}=new WebAssembly.Instance(${module(indexed)}).exports;
    function trap(f,p,v) {
      try { f(p,v); } catch(e) { return e instanceof WebAssembly.RuntimeError; }
      return false;
    }
    for(const f of [a,b,b])if(!trap(f,0,0)||!trap(f,0,7))return false;
    for(const end of [65536,131072]) {
      m.grow(1);
      const bytes=new Uint8Array(m.buffer);
      for(const f of [a,b,b]) {
        if(f(end-5,1)!==1 || f(end-4,0x12345678)!==0x12345678)return false;
        for(const bad of [end-3,end,-4,-1,-2147483648])
          if(!trap(f,bad,0)||!trap(f,bad,9))return false;
        if(bytes[end-1]!==0x12 || f(end-4,0)!==0x12345678)return false;
        if(!trap(f,end-4,1) || f(end-4,0)!==1)return false;
      }
    }
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(indexedTest)} FILE# PB @ SCRIPT> . S" WB-DIRECTS @ 0 > . WB-CHAINS @ 0 > . WB-RUNS @ 0 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 -1 -1 0$/, 'word limits handle empty memory, growth, unaligned access and prior stores in both native paths');
  // The pinned registers must survive the atomic retry and cold trap
  // through both entries. The page has one shared linear memory.
  const hot=[1,1,127,3,64,11,32,0,32,1,0xfe,0x1e,2,0,33,2,
    32,2,32,0,40,2,0,106,36,...leb(4096),
    35,...leb(4096),65,0,71,4,64,35,...leb(4096),15,11,65,0,11];
  const coreMemory=[0,97,115,109,1,0,0,0,...section(1,[1,96,2,127,127,1,127]),
    ...dualFunctions,...section(5,[1,3,1,1]),
    ...section(6,[...leb(4097),...Array(4097).fill([127,1,65,0,11]).flat()]),
    ...dualCode(hot)];
  const coreTest=add(`(()=>{
    const e=new WebAssembly.Instance(${module(coreMemory)}).exports;
    for(const f of [e.a,e.b,e.a]){
      const data=new Int32Array(e.m.buffer);
      data[16383]=14;
      if(f(65532,7)!==35 || data[16383]!==21 || f(0,0)!==0)return false;
      for(const bad of [-4,2,65536]){
        try{f(bad,17);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
      }
      if(f(65532,3)!==45 || data[16383]!==24)return false;
    }
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(coreTest)} FILE# PB @ SCRIPT> . S" WB-DIRECTS @ 0 > . WB-CHAINS @ 0 > . WB-RUNS @ 0 > . WB-DECODED @ ." PB @ GIVE PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 -1 -1 -1 0$/, 'native address, global and operand registers survive atomic RMW and traps');
  // Direct BL links forward, backward and self-recursive calls, and
  // unwinds cleanly through host growth/reentry, JS throws, traps and
  // watchdog budget limits.
  const blSelf=[1,1,127,...framePad,
    32,0,65,0,70,4,64,32,1,15,11,
    32,0,65,1,107,32,1,65,1,106,16,3,11];
  const blDeep=[0,...framePad,
    32,0,65,1,70,4,64,32,1,16,0,32,1,40,2,0,106,15,11,
    32,0,65,2,70,4,64,32,1,40,2,0,15,11,
    32,0,32,1,16,3,11];
  const blEntry=[0,...framePad,
    32,0,32,1,16,2,65,10,106,11];
  const blMod=[0,97,115,109,1,0,0,0,
    ...section(1,[2,96,1,127,1,127,96,2,127,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[3,1,1,1]),
    ...section(5,[1,1,1,2]),
    ...section(7,[4,1,101,0,1,1,100,0,2,1,115,0,3,1,109,2,0]),
    ...section(10,[3,...leb(blEntry.length),...blEntry,...leb(blDeep.length),...blDeep,...leb(blSelf.length),...blSelf])];
  const blTest=add(`(()=>{
    const marker=new TypeError('bl-host');
    let calls=0, reentered=false;
    const a=new WebAssembly.Instance(${module(blMod)},{e:{h(p){
      calls++;
      if(p===65536){
        a.m.grow(1);
        new Int32Array(a.m.buffer)[16384]=77;
        if(!reentered){reentered=true;if(a.e(5,3)!==18)throw new Error('reentry');}
      }
      if(p===-1)throw marker;
      return 11;
    }}}).exports;
    if(a.e(20,5)!==35)return false;
    if(a.e(1,65536)!==98 || !reentered)return false;
    try{a.e(1,-1);return false;}catch(e){if(e!==marker)return false;}
    try{a.e(2,131072);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    for(let i=0;i<100;i++)if(a.e(400,1)!==411)return false;
    return calls===2;
  })()`);
  // Verify all three direct call sites in the compiled words were patched to NOP+BL.
  const def1='HEX : BL1 DUP @ 1 WF-FUNC# @ WITHIN 0= IF DROP 0 EXIT THEN DUP 4 + @ DUP 8 * 74 + NEGATE 2PICK + @ D503201F = SWAP 4 * 3C + NEGATE ROT + @ FC000000 AND 94000000 = AND ;';
  const def2='HEX : BLN 0 WB-WORDS @ FOR R@ 1- 4 * WB-WORDLIST + @ DUP 4 + @ FOR DUP 18 + R@ 1- 4 * + @ OVER @ + BL1 IF SWAP 1+ SWAP THEN NEXT DROP NEXT ; BLN U. WB-DECODED @ U.';
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(blTest)} FILE# PB @ SCRIPT> .`,
    /^-1 -1\s+true\s+-1$/, 'direct BL links forward, backward and recursive calls and unwinds through host growth, throws, traps and budget');
  say(`S" ${def1}" PB @ GIVE`, /^$/, 'define direct BL site inspector');
  say(`S" ${def2}" PB @ GIVE PB @ KILL-INSIDE`,
    /^3 0$/, 'all direct call sites patch to NOP plus BL without decoding');
  // Direct BL also links bounded AOT leaves via trampolines and unwinds
  // cleanly if a linked bounded leaf traps at depth.
  const blLeaf=[1,2,127,...framePad,32,0,40,2,0,32,1,106,11];
  const blCaller=[0,...framePad,32,0,65,99,70,4,64,32,1,16,0,26,11,32,0,32,1,16,1,65,5,106,11];
  const blTop=[0,...framePad,32,0,65,99,70,4,64,32,1,16,0,26,11,32,0,32,1,16,2,65,1,106,11];
  const blLeafMod=[0,97,115,109,1,0,0,0,
    ...section(1,[2,96,1,127,1,127,96,2,127,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[3,1,1,1]),
    ...section(5,[1,1,1,1]),
    ...section(7,[2,1,116,0,3,1,109,2,0]),
    ...section(10,[3,...leb(blLeaf.length),...blLeaf,...leb(blCaller.length),...blCaller,...leb(blTop.length),...blTop])];
  const blLeafTest=add(`(()=>{
    const {t,m}=new WebAssembly.Instance(${module(blLeafMod)},{e:{h:x=>x}}).exports;
    new Int32Array(m.buffer)[4]=30;
    for(let i=0;i<20;i++)if(t(16,i)!==36+i)return false;
    try{t(65536,1);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    return t(16,4)===40;
  })()`);
  const defLeaf1='HEX : BL2 DUP @ 1 WF-FUNC# @ WITHIN 0= IF DROP 0 EXIT THEN DUP 4 + @ DUP 8 * 74 + NEGATE 2PICK + @ D503201F = SWAP 4 * 3C + NEGATE ROT + @ FC000000 AND 94000000 = AND ;';
  const defLeaf2='HEX : BLL 0 WB-WORDS @ FOR R@ 1- 4 * WB-WORDLIST + @ DUP 4 + @ FOR DUP 18 + R@ 1- 4 * + @ OVER @ + BL2 IF SWAP 1+ SWAP THEN NEXT DROP NEXT ; BLL U. WB-LEAVES @ 14 U< . WB-DECODED @ U.';
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(blLeafTest)} FILE# PB @ SCRIPT> .`,
    /^-1 -1\s+true\s+-1$/, 'direct BL links bounded AOT leaves and unwinds cleanly on a leaf trap');
  say(`S" ${defLeaf1}" PB @ GIVE`, /^$/, 'define bounded leaf BL site inspector');
  say(`S" ${defLeaf2}" PB @ GIVE PB @ KILL-INSIDE`,
    /^2 0 0$/, 'direct calls to bounded leaves patch to NOP plus BL and count WB-LEAVES');
  // Zero-unwind call_indirect links to WB-IND for both chain targets and
  // bounded AOT leaves, and unwinds cleanly on host reentry, throws, leaf
  // traps, signature mismatches, and out-of-bounds table entries.
  const indLeaf=[1,2,127,...framePad,32,0,40,2,0,32,1,106,11];
  const indChain=[0,...framePad,
    32,0,65,1,70,4,64,32,1,16,0,32,1,40,2,0,106,15,11,
    32,0,65,2,74,4,64,32,0,65,1,107,32,1,65,1,106,65,1,17,1,0,15,11,
    32,0,32,1,106,11];
  const indWrong=[0,...framePad,32,0,65,7,106,11];
  const indEntry=[0,...framePad,65,10,32,1,32,2,32,0,17,1,0,106,11];
  const indMod=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,1,127,1,127,96,2,127,127,1,127,96,3,127,127,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[4,1,1,0,2]),
    ...section(4,[1,112,0,4]),
    ...section(5,[1,1,1,2]),
    ...section(7,[2,1,101,0,4,1,109,2,0]),
    ...section(9,[1,0,65,0,11,3,1,2,3]),
    ...section(10,[4,...leb(indLeaf.length),...indLeaf,...leb(indChain.length),...indChain,
      ...leb(indWrong.length),...indWrong,...leb(indEntry.length),...indEntry])];
  const indTest=add(`(()=>{
    const marker=new TypeError('ind-host');
    let calls=0, reentered=false;
    const {e,m}=new WebAssembly.Instance(${module(indMod)},{e:{h(p){
      calls++;
      if(p===65536){
        m.grow(1);
        new Int32Array(m.buffer)[16384]=77;
        if(!reentered){reentered=true;if(e(0,16,2)!==42)throw new Error('reentry');}
      }
      if(p===-1)throw marker;
      return 11;
    }}}).exports;
    new Int32Array(m.buffer)[4]=30;
    for(let i=0;i<25;i++)if(e(0,16,i)!==40+i)return false;
    for(let i=0;i<25;i++)if(e(1,8,i)!==18+i)return false;
    if(e(1,1,65536)!==98 || !reentered)return false;
    try{e(1,1,-1);return false;}catch(err){if(err!==marker)return false;}
    try{e(0,131072,1);return false;}catch(err){if(!(err instanceof WebAssembly.RuntimeError))return false;}
    for(const bad of [2,3,99]){
      try{e(bad,1,1);return false;}catch(err){if(!(err instanceof WebAssembly.RuntimeError))return false;}
    }
    return e(0,16,4)===44 && e(1,6,2)===18 && calls===2;
  })()`);
  const defInd1='HEX : IND1 DUP @ C0000000 AND 80000000 = 0= IF DROP 0 EXIT THEN DUP 4C - @ D503201F = SWAP 40 - @ FC000000 AND 94000000 = AND ;';
  const defInd2='HEX : INDN 0 WB-WORDS @ FOR R@ 1- 4 * WB-WORDLIST + @ DUP 4 + @ FOR DUP 18 + R@ 1- 4 * + @ OVER @ + IND1 IF SWAP 1+ SWAP THEN NEXT DROP NEXT ; INDN U. WB-LEAVES @ 14 U< . WB-DECODED @ U.';
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(indTest)} FILE# PB @ SCRIPT> .`,
    /^-1 -1\s+true\s+-1$/, 'zero-unwind call_indirect handles chain targets, bounded leaves, reentry, throws, leaf traps and table errors');
  say(`S" ${defInd1}" PB @ GIVE`, /^$/, 'define indirect BL site inspector');
  say(`S" ${defInd2}" PB @ GIVE PB @ KILL-INSIDE`,
    /^2 0 0$/, 'indirect call sites patch to NOP plus BL WB-IND without decoding');
  // Direct return_call and indirect return_call_indirect link directly via
  // B / B WB-IND-TAIL without unwinding callers, and still unwind cleanly
  // on host reentry, throws, leaf traps, watchdog budget, and table errors.
  const tLeaf=[1,2,127,...framePad,32,0,40,2,0,32,1,106,11];
  const tPing=[0,...framePad,
    32,0,65,1,70,4,64,32,1,16,0,32,1,40,2,0,106,15,11,
    32,0,65,0,70,4,64,32,1,15,11,
    32,0,65,1,107,32,1,65,2,106,18,3,11];
  const tPong=[0,...framePad,
    32,0,65,0,70,4,64,32,1,15,11,
    32,0,65,1,107,32,1,65,3,106,65,1,19,1,0,11];
  const tTop=[0,...framePad,
    32,0,65,10,70,4,64,32,1,32,2,65,0,19,1,0,11,
    32,0,65,20,70,4,64,32,1,32,2,18,2,11,
    32,1,32,2,32,0,19,1,0,11];
  const tWrap=[0,...framePad,65,5,32,0,32,1,32,2,16,4,106,11];
  const tMod=[0,97,115,109,1,0,0,0,
    ...section(1,[3,96,1,127,1,127,96,2,127,127,1,127,96,3,127,127,127,1,127]),
    ...section(2,[1,1,101,1,104,0,0]),
    ...section(3,[5,1,1,1,2,2]),
    ...section(4,[1,112,0,4]),
    ...section(5,[1,1,1,2]),
    ...section(7,[3,1,119,0,5,1,116,0,4,1,109,2,0]),
    ...section(9,[1,0,65,0,11,3,1,2,3]),
    ...section(10,[5,...leb(tLeaf.length),...tLeaf,...leb(tPing.length),...tPing,
      ...leb(tPong.length),...tPong,...leb(tTop.length),...tTop,...leb(tWrap.length),...tWrap])];
  const tTest=add(`(()=>{
    const marker=new TypeError('tail-host');
    let calls=0, reentered=false;
    const {w,t,m}=new WebAssembly.Instance(${module(tMod)},{e:{h(p){
      calls++;
      if(p===65536){
        m.grow(1);
        new Int32Array(m.buffer)[16384]=77;
        if(!reentered){reentered=true;if(w(10,16,4)!==39)throw new Error('reentry');}
      }
      if(p===-1)throw marker;
      return 11;
    }}}).exports;
    new Int32Array(m.buffer)[4]=30;
    for(let i=0;i<20;i++)if(w(10,16,i)!==35+i || t(10,16,i)!==30+i)return false;
    if(w(20,6,1)!==21 || t(20,6,1)!==16)return false;
    if(w(20,1000,0)!==2505 || t(20,1000,0)!==2500)return false;
    if(w(20,1,65536)!==93 || !reentered)return false;
    try{w(20,1,-1);return false;}catch(err){if(err!==marker)return false;}
    try{w(10,131072,1);return false;}catch(err){if(!(err instanceof WebAssembly.RuntimeError))return false;}
    try{t(10,131072,1);return false;}catch(err){if(!(err instanceof WebAssembly.RuntimeError))return false;}
    try{w(3,1,1);return false;}catch(err){if(!(err instanceof WebAssembly.RuntimeError))return false;}
    return w(20,4,2)===17 && calls===2;
  })()`);
  const defTail1='HEX : TD1 DUP 4 + @ >R DUP 18 - R@ 4 * - DUP @ FC000000 AND 14000000 = SWAP 0 OVER 4 - @ A8C13B0D = IF 4 + THEN OVER 4 - OVER - @ A8C1330B = IF 4 + THEN NIP ROT 38 - SWAP - R> 8 * - @ D503201F = AND ;';
  const defTail2='HEX : T1 DUP @ C0000000 AND DUP 40000000 = IF DROP TD1 EXIT THEN C0000000 = IF DUP 1C - @ D503201F = SWAP 14 - @ FC000000 AND 14000000 = AND EXIT THEN DROP 0 ;';
  const defTail3='HEX : TN 0 WB-WORDS @ FOR R@ 1- 4 * WB-WORDLIST + @ DUP 4 + @ FOR DUP 18 + R@ 1- 4 * + @ OVER @ + T1 IF SWAP 1+ SWAP THEN NEXT DROP NEXT ; TN U. WB-DECODED @ U.';
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(tTest)} FILE# PB @ SCRIPT> .`,
    /^-1 -1\s+true\s+-1$/, 'direct and indirect return_call stay linked across deep recursion, host reentry, throws, leaf traps and table errors');
  say(`S" ${defTail1}" PB @ GIVE`, /^$/, 'define direct tail B site inspector');
  say(`S" ${defTail2}" PB @ GIVE`, /^$/, 'define indirect tail B site inspector');
  say(`S" ${defTail3}" PB @ GIVE PB @ KILL-INSIDE`,
    /^5 0$/, 'all direct and indirect tail sites patch to NOP plus B without decoding');
  // Adversarial WB-IND / WB-IND-TAIL test: 0/1/2/3-arg signatures, pinned-local
  // aliased arg on tail call (without WF-PIN-SAVE), empty table slot trap, and
  // direct-BL -> host import -> Lparent / Lparent_stop trap recovery.
  const a0=[0,...framePad,65,7,11];                                                    // ()->7
  const a1=[0,...framePad,32,0,65,10,106,11];                                          // (x)->x+10
  const a2=[0,...framePad,32,0,32,1,65,2,116,106,11];                                  // (x,y)->x+(y<<2)
  const a3=[0,...framePad,32,0,32,1,106,32,2,107,11];                                  // (x,y,z)->x+y-z
  // Pinned caller with local 0 hot + tail call passing pinned local directly as arg 0
  const aTail1=[1,1,127,...framePad,32,0,65,1,106,33,1,32,1,32,0,106,33,1,32,1,32,0,106,33,1,32,1,65,1,19,1,0,11];
  // Dispatcher testing 0/1/2/3-arg call_indirect and return_call_indirect + empty slot 4
  const aDisp=[0,...framePad,
    32,0,65,0,70,4,64,65,0,19,0,0,11,                                                  // mode 0: 0-arg tail -> 7
    32,0,65,1,70,4,64,32,1,18,4,11,                                                    // mode 1: pinned 1-arg tail -> (3*x+1)+10
    32,0,65,2,70,4,64,32,1,32,2,65,2,19,2,0,11,                                        // mode 2: 2-arg tail -> x+(y<<2)
    32,0,65,3,70,4,64,32,1,32,2,65,5,65,3,19,3,0,11,                                   // mode 3: 3-arg tail -> x+y-5
    32,0,65,4,70,4,64,32,1,65,4,19,1,0,11,                                             // mode 4: empty table slot 4 tail -> trap!
    32,0,65,5,70,4,64,65,0,17,0,0,32,1,65,1,17,1,0,106,32,1,32,2,65,2,17,2,0,106,      // mode 5: 0+1+2+3-arg non-tail
      32,1,32,2,65,3,65,3,17,3,0,106,15,11,
    32,1,65,4,17,1,0,11];                                                              // mode 6+: empty slot 4 non-tail -> trap!
  const aMod=[0,97,115,109,1,0,0,0,
    ...section(1,[4,96,0,1,127,96,1,127,1,127,96,2,127,127,1,127,96,3,127,127,127,1,127]),
    ...section(3,[6,0,1,2,3,1,3]),
    ...section(4,[1,112,0,6]),
    ...section(5,[1,0,1]),
    ...section(7,[1,1,100,0,5]),
    ...section(9,[1,0,65,0,11,4,0,1,2,3]),
    ...section(10,[6,...leb(a0.length),...a0,...leb(a1.length),...a1,...leb(a2.length),...a2,
      ...leb(a3.length),...a3,...leb(aTail1.length),...aTail1,...leb(aDisp.length),...aDisp])];
  check(`const {d}=new WebAssembly.Instance(${module(aMod)}).exports;
    for(let i=0;i<16;i++){
      if(d(0,0,0)!==7)return false;
      if(d(1,i,0)!==3*i+11)return false;
      if(d(2,i,3)!==i+12)return false;
      if(d(3,i,9)!==i+4)return false;
      if(d(5,i,4)!==7+(i+10)+(i+16)+(i+4-3))return false;
    }
    for(const m of [4,6]){
      try{d(m,1,2);return false;}catch(e){if(!(e instanceof WebAssembly.RuntimeError))return false;}
    }
    return d(1,20,0)===71 && d(5,10,2)===54;`,
    'true', 'indirect and tail indirect calls cover 0/1/2/3 args, pinned aliased arg, and empty table traps');
  // Wave 7 adversarial test: callee-saved x11..x14 integrity across 3-level
  // pinned BL chain, bounded AOT leaf (WB-LEAF-TRAMP), call_indirect (WB-IND),
  // return_call_indirect (WB-IND-TAIL), deep operand-stack WF-CS-ALL callee,
  // Lunwind_direct + empty/non-empty import cache across 2 sibling instances,
  // host reentry, memory.grow, and host throws!
  const csLeaf=[1,4,127,...framePad,
    32,0,32,1,106,34,2,32,0,106,34,3,32,1,106,34,4,32,2,106,34,5,
    32,2,32,3,106,32,4,106,32,5,106,32,0,40,2,0,106,11]; // bounded leaf using locals 0..5 -> clobbers x11..x14!
  const csDeep=[0,...framePad,
    32,0,32,1,32,0,65,1,106,32,1,65,2,106,32,0,65,3,106,32,1,65,4,106,
    32,0,65,5,106,32,1,65,6,106,32,0,65,7,106,32,1,65,8,106,32,0,65,9,106,32,1,65,10,106,
    ...Array(11).fill(106),11]; // 12 live operand stack values -> forces WF-CS-ALL!
  // inner (func 4): pins 4 hot locals (0,1 read-only params; 2,3 mutated) across
  // empty import (0), i32 import (1), bounded leaf (2), deep callee (3), and indirect leaf/chain!
  const csInner=[1,2,127,...framePad,
    32,0,32,1,106,33,2, 32,0,65,3,106,33,3,
    16,0,                                       // call empty (or non-empty!) 0-arg void import
    32,0,32,1,16,2, 32,2,106,33,2,              // direct BL to bounded leaf (WB-LEAF-TRAMP)
    32,0,32,1,16,3, 32,3,106,33,3,              // direct BL to WF-CS-ALL callee
    32,0,32,1,65,0,17,1,0, 32,2,106,33,2,       // call_indirect to bounded leaf
    32,0,32,1,65,1,17,1,0, 32,3,106,33,3,       // call_indirect to WF-CS-ALL callee
    32,0,32,1,16,1, 32,2,106,33,2,              // direct call to JS i32 import (Lunwind_direct!)
    32,0,32,1,106, 32,2,106, 32,3,106,          // read ALL 4 pinned locals AFTER every call!
    32,0,32,1,106, 32,2,106, 32,3,106, 106,11]; // repeat to guarantee high local hotness
  // tail trampoline (func 5): tail-calls inner via return_call_indirect (table[2])
  const csTail=[0,...framePad,32,0,32,1,65,2,19,1,0,11];
  // mid (func 6): pins 4 hot locals (0,1,2,3) across 2 calls to inner (direct + tail tramp)
  const csMid=[1,2,127,...framePad,
    32,0,65,5,106,33,2, 32,1,65,7,106,33,3,
    32,0,32,1,16,4, 32,2,106,33,2,
    32,0,32,1,16,5, 32,3,106,33,3,
    32,0,32,1,106,32,2,106,32,3,106,
    32,0,32,1,106,32,2,106,32,3,106,106,11];
  // top (func 7): pins 4 hot locals across loop calling mid
  const csTop=[1,2,127,...framePad,
    32,0,33,2, 32,1,33,3,
    32,0,32,1,16,6, 32,2,106,33,2,
    32,0,32,1,16,6, 32,3,106,33,3,
    32,0,32,1,106,32,2,106,32,3,106,
    32,0,32,1,106,32,2,106,32,3,106,106,11];
  const csMod=[0,97,115,109,1,0,0,0,
    ...section(1,[2,96,0,0,96,2,127,127,1,127]),
    ...section(2,[2,1,101,1,118,0,0,1,101,1,104,0,1]),
    ...section(3,[6,1,1,1,1,1,1]),
    ...section(4,[1,112,0,4]),
    ...section(5,[1,1,1,3]),
    ...section(7,[3,1,116,0,7,1,108,0,2,1,109,2,0]),
    ...section(9,[1,0,65,0,11,3,2,3,4]),
    ...section(10,[6,...leb(csLeaf.length),...csLeaf,...leb(csDeep.length),...csDeep,
      ...leb(csInner.length),...csInner,...leb(csTail.length),...csTail,
      ...leb(csMid.length),...csMid,...leb(csTop.length),...csTop])];
  const csOracle=(a,b,mem0,hVal)=>{
    const leaf=(x,y)=>{const l2=x+y,l3=l2+x,l4=l3+y,l5=l4+l2;return (l2+l3+l4+l5+mem0)|0;};
    const deep=(x,y)=>(6*x+6*y+55)|0;
    const inner=(x,y)=>{
      let l2=(x+y)|0, l3=(x+3)|0;
      l2=(l2+leaf(x,y))|0; l3=(l3+deep(x,y))|0;
      l2=(l2+leaf(x,y))|0; l3=(l3+deep(x,y))|0;
      l2=(l2+hVal)|0;
      return ((x+y+l2+l3)+(x+y+l2+l3))|0;
    };
    const mid=(x,y)=>{
      let l2=(x+5)|0, l3=(y+7)|0;
      l2=(l2+inner(x,y))|0; l3=(l3+inner(x,y))|0;
      return ((x+y+l2+l3)+(x+y+l2+l3))|0;
    };
    let l2=a, l3=b;
    l2=(l2+mid(a,b))|0; l3=(l3+mid(a,b))|0;
    return ((a+b+l2+l3)+(a+b+l2+l3))|0;
  };
  check(`
    const mod=${module(csMod)};
    const marker=new RangeError('cs-throw');
    let vHits=0, hHits=0, reentered=false;
    const instA=new WebAssembly.Instance(mod,{e:{
      v(){},
      h(x,y){
        hHits++;
        if(x===16 && !reentered){
          reentered=true;
          instA.m.grow(1);
          if(instA.t(4,5)!==${csOracle(4,5,19,11)})throw new Error('reentry-cs');
        }
        if(x===24)throw marker;
        return 11;
      }
    }}).exports;
    const instB=new WebAssembly.Instance(mod,{e:{v(){vHits++;},h:()=>11}}).exports;
    new Int32Array(instA.m.buffer)[1]=19;
    new Int32Array(instA.m.buffer)[4]=19;
    new Int32Array(instB.m.buffer)[1]=19;
    for(let i=0;i<10;i++){
      if(instA.t(4,5)!==${csOracle(4,5,19,11)})return false;
      if(instB.t(4,5)!==${csOracle(4,5,19,11)})return false;
    }
    if(vHits!==40)return false;
    if(instA.t(16,5)!==${csOracle(16,5,19,11)} || !reentered)return false;
    try{instA.t(24,5);return false;}catch(e){if(e!==marker)return false;}
    return instA.t(4,5)===${csOracle(4,5,19,11)} && instA.l(4,5)===${((4+5)+(4+5+4)+(4+5+4+5)+(4+5+4+5+4+5)+19)|0};`,
    'true', 'callee-saved x11..x14 survive BL, WB-LEAF-TRAMP, WB-IND, WB-IND-TAIL, WF-CS-ALL, Lunwind_direct, reentry, grow, throw, and sibling import cache');
  // Wave 7 WB-EXPORT-PREP cache coherence across bounded leaf (kind 1) and
  // non-leaf primary-stack (kind 2) exports, memory.grow, sibling instances, and GC.
  const expMod=[0,97,115,109,1,0,0,0,
    ...section(1,[4,96,0,1,127,96,1,127,1,127,96,2,127,127,1,127,96,3,127,127,127,1,127]),
    ...section(3,[6,0,1,2,3,1,2]),
    ...section(5,[1,1,1,3]),
    ...section(7,[7,2,108,48,0,0,2,108,49,0,1,2,108,50,0,2,2,108,51,0,3,2,110,49,0,4,2,110,50,0,5,1,109,2,0]),
    ...section(10,[6,
      ...body(65,0,40,2,0),                                                 // l0: () -> mem[0]
      ...body(32,0,40,2,0,65,1,106),                                        // l1: (p) -> mem[p]+1
      ...body(32,0,40,2,0,32,1,106),                                        // l2: (p,x) -> mem[p]+x
      ...body(32,0,32,1,106,32,2,107),                                      // l3: (a,b,c) -> a+b-c
      ...body(...framePad,32,0,16,1,65,10,106),                             // n1: non-leaf (p) -> l1(p)+10
      ...body(...framePad,32,0,32,1,16,2,65,20,106)])];                     // n2: non-leaf (p,x) -> l2(p,x)+20
  const expCachePre=add(`(()=>{
    const mod=${module(expMod)};
    const a=new WebAssembly.Instance(mod).exports;
    const b=new WebAssembly.Instance(mod).exports;
    new Int32Array(a.m.buffer)[0]=100; new Int32Array(b.m.buffer)[0]=200;
    for(let i=0;i<20;i++){
      if(a.l0()!==100 || b.l0()!==200)return false;
      if(a.l1(0)!==101 || b.l1(0)!==201)return false;
      if(a.l2(0,i)!==100+i || b.l2(0,i)!==200+i)return false;
      if(a.l3(10,i,3)!==7+i)return false;
      if(a.n1(0)!==111 || b.n1(0)!==211)return false;
      if(a.n2(0,i)!==120+i || b.n2(0,i)!==220+i)return false;
    }
    a.m.grow(1);
    new Int32Array(a.m.buffer)[16384]=777;
    if(a.l1(65536)!==778 || a.n1(65536)!==788 || a.n2(65536,5)!==802)return false;
    globalThis.__expA=a; globalThis.__expB=b;
    return true;
  })()`);
  const expCachePost=add(`(()=>{
    const a=globalThis.__expA, b=globalThis.__expB;
    for(let i=0;i<10;i++){
      if(a.l0()!==100 || b.l0()!==200 || a.l1(65536)!==778 || a.l2(65536,i)!==777+i)return false;
      if(a.n1(65536)!==788 || b.n1(0)!==211 || a.n2(65536,i)!==797+i || b.n2(0,i)!==220+i)return false;
    }
    return true;
  })()`);
  say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(expCachePre)} FILE# PB @ SCRIPT> . S" COLLECT" PB @ GIVE ${hex(expCachePost)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1 true\s+-1$/, 'WB-EXPORT-PREP cache stays coherent across leaf and non-leaf exports, sibling instances, memory.grow and GC');
};
