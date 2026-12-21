\ canvasjs.fth: the few float words of canvas2d.fth, for the VM in JavaScript. All others are in canvaspl.fth. See canvas64.fth.
HEX
CODE K-SETUP J.kf = new Float32Array(2); J.ki = new Int32Array(J.kf.buffer);
  J.k2 = (a, b) => { J.ki[0] = a; J.ki[1] = b; }; ;
K-SETUP
CODE ~+ a b -- J.ki[0] { J.k2(a,b); J.kf[0]=J.kf[0]+J.kf[1]; } ;
CODE ~- a b -- J.ki[0] { J.k2(a,b); J.kf[0]=J.kf[0]-J.kf[1]; } ;
CODE ~* a b -- J.ki[0] { J.k2(a,b); J.kf[0]=J.kf[0]*J.kf[1]; } ;
CODE ~/ a b -- J.ki[0] { J.k2(a,b); J.kf[0]=J.kf[0]/J.kf[1]; } ;
CODE ~< a b -- -(J.kf[0]<J.kf[1]) { J.k2(a,b); } ;
CODE ~SQRT a -- J.ki[0] { J.ki[0]=a; J.kf[0]=Math.sqrt(J.kf[0]); } ;
CODE N>~ n -- J.ki[0] { J.kf[0]=n; } ;
CODE ~>N a -- J.kf[0]!==J.kf[0]?0:Math.max(-2147483648,Math.min(2147483647,Math.floor(J.kf[0]))) { J.ki[0]=a; } ;
: K-FAST ( -- ) ;
