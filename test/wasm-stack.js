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
  check(`return new WebAssembly.Instance(${module(tailBytes)}).exports.run(2000);`,
    '42','direct and indirect tail calls reuse a browser stack frame');
};
