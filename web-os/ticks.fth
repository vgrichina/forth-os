\ ticks.fth: the timer behind Ctrl-C, and errors. Loaded after console.fth.

\ The VM runs an xt that somebody leaves in cell 0 between two words, or at the head of a loop
\ It must come in one piece: a DataView writes byte by byte, and the VM may look in between
CODE TIMER  xt -- { tell(`setInterval(() => { more([]); I[0] = ${xt}; }, 55)`) } ;
CODE WHY   -- a u { const a = 0x10A000, m = String(error).slice(0,200), u = m.length;
  for (let i = 0; i < u; i++) D.setUint8(a + i, m.charCodeAt(i)); } ;
CODE ON-FAULT  xt -- { fault = xt } ;
: FAULT    ." CPU fault: " WHY TYPE FAIL ;
' FAULT ON-FAULT  ' TICK TIMER
