// Scripts for test/js262.js that try the built-in library. What is right is what node says
const math = (f, list) => `[${list}].map(x=>Math.${f}(x)).map(x=>x===0?1/x:x.toPrecision(14)).join()`;
const some = '0,-0,1,-1,.5,-.5,.1,.3,.45,.7,.98,-.99,1.3,2,2.7,3,-4,7.5,10,33,100,-720,1e5,1e-3,1e-9,1e-300,5e-324,1e300,NaN,Infinity,-Infinity,Math.PI,Math.PI/2,Math.PI/4,0.6931471805599453';
const lines = require("fs").readFileSync(__dirname + "/js262-lib.txt", "utf8").split("\n").filter(l => l && l[0] !== "#");
module.exports = [
  // Math
  ...'sin cos tan exp expm1 log log1p log2 log10 atan asin acos sinh cosh tanh asinh acosh atanh cbrt fround sqrt sign clz32 trunc round floor ceil'.split(' ').map(f => math(f, some)),
  math('sin', '1e6,1e7,823549.6,823550,1e10,1e15,1e22,123456789012,1.7e308,2**60,2**100,6381956970095103*2**797'), math('cos', '1e6,1e7,1e10,1e15,1e22,2**100,6381956970095103*2**797,11,22,355'),
  '[[1,2],[-1,2],[1,-2],[-1,-2],[0,1],[-0,1],[0,-1],[-0,-1],[1,0],[0,0],[-0,-0],[1/0,1/0],[1/0,-1/0],[1,1/0],[1,-1/0],[1e-300,1e300],[NaN,1]].map(([y,x])=>Math.atan2(y,x).toPrecision(14)).join()',
  '[[2,.5],[2,-1],[2,-2],[10,-5],[10,308],[10,309],[1.0001,1e5],[.5,1100],[2,1023.5],[-2,3],[-2,.5],[-8,1/3],[0,-1],[-0,-3],[-0,-2],[1,1/0],[1.1,1/0],[.9,-1/0],[7,.1],[1e-310,.3],[2,-1074],[2,-1075],[10,15],[3,40],[1.5,80],[NaN,0],[0,NaN],[1+1e-9,3e9],[-1.5,3]].map(([a,b])=>(a**b).toPrecision(14)).join()',
  'let b=0;for(let i=-300;i<=300;i++)if(Math.abs(10**i/Number("1e"+i)-1)>3e-16)b++;b', '[2**53,3**33,10**15,10**22,(-3)**3,1.1**2,99**99].join()',
  'Math.hypot(3,4)+","+Math.hypot()+","+Math.hypot(1e200,1e200).toPrecision(12)+","+Math.hypot(NaN,Infinity)+","+Math.hypot(-2)', '[Math.E,Math.PI,Math.LN2,Math.LN10,Math.LOG2E,Math.LOG10E,Math.SQRT2,Math.SQRT1_2].join()',
  'String(Math)+Object.keys(Math).length+Math.log.name+Math.log.length+Math.log', 'let d=Object.getOwnPropertyDescriptor(Math,"exp");[typeof d.value,d.writable,d.enumerable,d.configurable,"get" in d].join()', 'Math.log=5;Math.log+Math.exp(0)', 'delete Math.log;Math.exp(1);typeof Math.log',
  'Object.getOwnPropertyNames(Math).filter(x=>x!="f16round"&&x!="sumPrecise").sort().join()', 'Math.PI=4;Math.PI>3.2', 'Math.imul(0xffffffff,5)+Math.clz32(-1)+Math.clz32(.5)',
  // Number
  '[0,1.005,1.45,8.345,.5,1.5,2.5,1e20,1.23e-7,123.456,-1.5,0.000001,1e21,NaN,-0.0001].map(x=>[0,1,2,3,7,20].map(n=>x.toFixed(n)).join()).join("|")', '[0,1,1.25,1.35,123456,1e21,1.5e-7,9.99,99.99,-5.5,1/3].map(x=>[1,2,3,7,21,30].map(n=>x.toPrecision(n)).join()).join("|")',
  '[0,1,1.25,123456,1e21,1.5e-7,9.99,-5.5,1/3,5e-324,1.7976931348623157e308].map(x=>[undefined,0,1,2,7,20].map(n=>x.toExponential(n)).join()).join("|")', '(1.5).toFixed(101)', '(1.5).toPrecision(0)', '(5).toString(1)', '[(1e21).toFixed(2),(0.1).toFixed(100).length,(NaN).toPrecision(999),(1/0).toExponential(999)].join()',
  '[255,-255,.5,1/3,-0.1,2**53-1,123.456,1e-7,NaN,-1/0,4294967295].map(x=>[2,3,8,16,36].map(r=>x.toString(r)).join()).join("|")', '(25).toString(36)+(0).toString(2)+Number.prototype.toString.call(new Number(7),2)', 'Number.prototype.toString.call("7")',
  '["12px","-0x1F","0x","  42 ","",".5","-","1e3","9007199254740993","+7","123456789012345678901234567890","\\u00a05","Infinity"].map(x=>parseInt(x)).join()', '[parseInt("zz",36),parseInt("12",3),parseInt("9",8),parseInt("11",1),parseInt("11",37),parseInt("0x1f",16),parseInt("0x1f",10),parseInt("101",2),parseInt("7",0),parseInt("7",4294967298),parseInt(null,36),parseInt("\\u0130",36)].join()', '1/parseInt("-0")',
  '["3.14abc","-.5e-3x",".","-","1e","1e+","Infinityx","-Infinity","1.5.5","0x10","  7","5e-324","1_0"].map(x=>parseFloat(x)).join()', '1/parseFloat("-0")', '[1,1.5,"1",NaN,Infinity,2**53,-0].map(x=>[Number.isInteger(x),Number.isSafeInteger(x),Number.isFinite(x),Number.isNaN(x)].join()).join("|")',
  '[Number.MAX_VALUE,Number.MIN_VALUE,Number.EPSILON,Number.MAX_SAFE_INTEGER,Number.MIN_SAFE_INTEGER,Number.POSITIVE_INFINITY,Number.NEGATIVE_INFINITY,Number.NaN].join()', 'Number.parseFloat===parseFloat&&Number.parseInt===parseInt', '[1234567.891,0,-1234.5,1e21,.1234567,999.9999,NaN].map(x=>x.toLocaleString("en-US")).join("|")', '(1234.5).toLocaleString("en-US",{style:"currency",currency:"USD"})+(0.256).toLocaleString("en-US",{style:"percent"})+(5).toLocaleString("en-US",{minimumFractionDigits:2})',
  ...lines
];
