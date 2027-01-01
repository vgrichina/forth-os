// Scripts for test/js262.js. What is right is what node says
module.exports = [
  // expressions
  'const f=Object.is,d=Object.getOwnPropertyDescriptor(Object,"is");[f.length,f.name,d.writable,d.configurable,d.enumerable,f(0,-0),f(-0,-0),f(NaN,NaN),f(1,1),f(1,"1"),f(Symbol(),Symbol()),f(42n,BigInt("42")),f()]',
  'const f=BigInt.prototype.toString,x=-0x1234567890abcdef000000000000001n;let calls=0;const radix={valueOf(){calls++;return 16.9}};let e;try{f.call(1,radix)}catch(t){e=t.name}[e,calls,f.call(x,radix),calls,(0n).toString(16),(0xffffffffffffffffffffn).toString(16),(32n).toString(2),(123n).toString()].join()',
  'const a=[1,2,3];let log="";const p=Object.create(Array.prototype,{1:{get(){log+="g";return 7}}});const r=a.map(function(v,i,o){log+=this===p&&o===a?i:"?";if(!i){delete a[1];Object.setPrototypeOf(a,p);a.push(4)}return v+i},p);[r.join(),r.length,log]',
  'const a=[1,2,3];const r=a.map((v,i)=>{if(!i)a.length=1;return v});[r.join(),r.length,1 in r]',
  'const a=[1,2];let out={};a.constructor={[Symbol.species]:function(n){out.size=n;return out}};const r=a.map((v,i)=>v+i);[r===out,out[0],out[1],out.size]',
  'const a=[1,2],out=[0,0];a.constructor={[Symbol.species]:function(){return out}};let calls=0;try{a.map(v=>{calls++;Object.freeze(out);return v})}catch(e){[e.name,calls,out.join()]}',
  'const s=[];const a=new Proxy({0:7,2:9,length:3},{has(o,k){s.push("h"+k);return k in o},get(o,k){s.push("g"+k);return o[k]}});[Array.prototype.map.call(a,(v,i)=>v+i).join(),s.join()]',
  'function f(...v){return [this.x,v.length,v[0],v[1]===undefined,v[2]].join()}f.apply({x:"receiver"},[1,,3])',
  'function f(...v){return [v.length,typeof v[0],v[1],v[2]===undefined].join()}let log="";const a={get length(){log+="l";return 3},get 0(){log+="0";return Symbol()},get 1(){log+="1";return 8}};f.apply(null,a)+":"+log',
  'function f(...v){return v.length}let a=Array.from({length:257},(_,i)=>i);[f.apply(null,[]),f.apply(null,a),f.apply(null,null)].join()',
  '[Math.max(-2147483648,-1),Math.min(-2147483648,-1),Math.max(2147483647,1),Math.min(2147483647,1)].join()',
  '[1/Math.min(+0,-0),1/Math.max(-0,+0),Math.min(1.25,2),Math.max(-2.5,-3),Math.min(),Math.max(),Math.max(1,2,3)].join()',
  'let log="";const a={valueOf(){log+="a";return NaN}},b={valueOf(){log+="b";return 4}};[Math.max(a,b),log].join()',
  '[0,-0,1,-2147483648,1.25,Number.MIN_VALUE,Number.MAX_VALUE,NaN,Infinity,-Infinity,"1",null,undefined,1n,Symbol(),new Number(1)].map(Number.isFinite).join()',
  'let calls=0;const radix={valueOf(){calls++;return 16.9}},values=[0,-0,15,16,0x7fffffff,-0x80000000,0x80000000,0xffffffff,-0xffffffff,0x100000000,-1.25,NaN,Infinity,new Number(42)];const parts=values.map(x=>x.toString(radix));let e;try{(1).toString(1)}catch(t){e=t.name}[parts.join("/"),calls,e,(33).toString(10),(7).toString(2)].join("|")',
  '1+2*3', '(1+2)*3-4/8%3', '2**10', '-7%3', '7.5%2', '1/3', '0.1+0.2', '1e21+1', '5/0', '-5/0', '0/0', '-0', '1/-0', '0xff+0b11+0o17', '.5+5.', '1_000',
  '2147483647+1', '-2147483648-1', '65536*65536', '123456789*987654321', '1<<31', '1<<32', '-1>>>0', '-1>>>28', '-8>>1', '~5', '5&3|8^1', '3.7|0', '-3.7|0', '4294967297|0',
  '1<2', '"a"<"b"', '"10"<"9"', '10<"9"', 'null>=0', 'undefined==null', 'null==0', 'NaN==NaN', '"1"==1', 'true==1', '"x"==="x"', '1!=="1"', '({})=="[object Object]"', '[1]==1',
  '!0', '!!"a"', 'typeof 1+typeof ""+typeof undefined+typeof null+typeof {}+typeof print+typeof true+typeof zork', 'void 0', '1,2,3', 'true?1:2', '1&&2', '0||3', 'null??4', '0??4',
  '"a"+1+2', '1+2+"a"', '1+null', '1+undefined', '"5"*"2"', '"5"-2', '+"  12  "', '+""', '+"1x"', '+[]', '+{}', '+"0x1F"', '[]+{}', '[1,2]+[3]', 'null+"x"', '+true',
  'let a=5; a+=2; a*=3; a-=1; a/=4; a%=3; a<<=3; a|=1; a^=2; a**=2; a', 'let i=5; [i++,i,++i,i--,--i].join()', 'let s="1"; s++; s', 'let u; u??=5; u||=6; u&&=7; u', 'var x=y=3; x+y',
  '"\\n\\t\\x41\\u0042\\u{43}\\\\".length+"\\x41\\u0042\\u{43}"', '"a\\\nb"', "'it\\'s'", '`a${1+1}b${`c${3}`}d`', '`line1\nline2`.length', '"😀".length+"é".charCodeAt(0)', '"\\u{1F600}".length',
  // statements
  'var r="";for(var i=0;i<5;i++)r+=i;r', 'let s=0;for(let i=1;i<=100;i++){if(i%2)continue;if(i>50)break;s+=i}s', 'let n=5,f=1;while(n)f*=n--;f', 'let n=0;do n++;while(n<10);n',
  'let q="";outer:for(let i=0;i<3;i++){for(let j=0;j<3;j++){if(j==1)continue outer;if(i==2)break outer;q+=i+","+j+";"}}q', 'a:{print(1);break a;print(2)}print(3)', 'let r="";for(const k in {b:1,a:2,2:3,1:4})r+=k;r',
  'let r=0;for(const x of [1,2,3])r+=x;r', 'let r="";for(const c of "a😀b")r+=c.length;r', 'for(var i=0,j=10;i<j;i++,j--);i+j', 'let i=0;for(;;){if(++i>9)break}i', 'if(0)1;else if(1)2;else 3',
  'function w(x){switch(x){case 1:return "one";case 2:case 3:return "two";default:return "many";case "s":return "str"}}[w(1),w(2),w(3),w(4),w("s"),w("1")].join()', 'let r="";switch(2){case 1:r+=1;case 2:r+=2;case 3:r+=3;break;case 4:r+=4}r',
  'var a=1;{let a=2;{let a=3;print(a)}print(a)}a', 'let x=1;{print(typeof x)}x', '{function f(){return 1}}f()', 'print(h());function h(){return "hoisted"}', 'print(v);var v=1;v', 'try{q;let q=1}catch(e){print(e.name)}', 'const c=1;try{c=2}catch(e){print(e.name)}c',
  'let i=0\nlet j=i\n++i\n;[i,j].join()', 'function f(){return\n1}f()', 'let a=1\nlet b=a\n(1,2)', 'var a=1;var a;a', 'let a;let a', 'let a;var a', ';;;', '', '{}', '"use strict";undeclared=1', 'undeclared=1;undeclared', 'nope', 'x=', 'let 1', 'if(', 'break', 'return 1', '"abc', '1..toString()', 'a b', '({a:1}).a', '/*c*/1//d\n+1',
  // functions and closures
  'function fib(n){return n<2?n:fib(n-1)+fib(n-2)}fib(20)', 'function f(a,b,c){return a+"/"+b+"/"+c+"/"+arguments.length}f(1,2)+f(1,2,3,4)', 'let c=0;function mk(){let n=0;return()=>++n}let f=mk(),g=mk();f();f();g();[f(),g()].join()',
  'let l=[];for(let i=0;i<3;i++)l.push(()=>i);l.map(f=>f()).join()', 'var l=[];for(var i=0;i<3;i++)l.push(()=>i);l.map(f=>f()).join()', 'let l=[];for(let i=0;i<3;i++){l.push(()=>i++);l[0]()}l.map(f=>f()).join()', 'let l=[];for(const x of [1,2,3]){let y=x*2;l.push(()=>x+y)}l.map(f=>f()).join()',
  '(function(){return this===undefined})()', '(function(){"use strict";return this===undefined})()', '(function(){return typeof this}).call(5)', '(function(){"use strict";return typeof this}).call(5)', 'let o={f(){return (()=>this.x)()},x:9};o.f()',
  'function f(a=1,b=a+1,...r){return [a,b,r.length].join()}[f(),f(5),f(5,6,7,8),f(undefined,1)].join("|")', 'function f(){}f.length+f.name+((a,b,c=1,d)=>1).length', '(function x(n){return n?n*x(n-1):1})(5)', 'let f=function g(){return typeof g};f()+typeof g', 'function f(){return arguments}f(1,2,3)[1]+f(4).length',
  'function f(){var x=1;function g(){return x++}g();g();return x}f()', 'function f(n){if(n==0)return "done";return f(n-1)}f(500)', 'function g(){g()}try{g()}catch(e){print(e.name)}', '[1,2,3].reduce((a,b)=>a+b)', '(a=>b=>c=>a+b+c)(1)(2)(3)', 'f.x=5;function f(){}f.x', 'Math.max(...[1,5,3],4)', 'let f=async=>async;f(3)', 'new.target', 'function F(){return new.target===F}print(F());new F()',
  'function f(a){a=2;return arguments.length+a}f(1)', 'function f(){try{return 1}finally{print("f")}}f()', 'function f(){for(const x of [1,2,3]){try{if(x==2)return x}finally{print("x"+x)}}}f()', 'function f(){for(let i=0;i<3;i++){try{continue}finally{print(i)}}return "e"}f()', 'function f(){try{throw 1}catch{return 2}finally{return 3}}f()', 'function f(){l:try{return 1}finally{break l}return 9}f()',
  // Dense and generic iterable call and construction spreads.
  'const f=(...x)=>x.join(); function forward(...r){return f(...r)} [forward(),forward(1),forward(2,3,4),[0,...[1,2],3,...[4,5]].join()].join("|")',
  'const a=[1,2], o={a:4,f(...z){return this.a+z.join("")}}; [o.f(...a),o?.f(...a),(null)?.f(...a)].join("|")',
  'let reads=0; const a=[1,2]; Object.defineProperty(a,Symbol.iterator,{get(){reads++;return function*(){yield 7;yield 8}}}); function f(...x){return x.join()} class C{constructor(...x){this.v=x.join()}} [f(...a),new C(...a).v,reads].join("|")',
  'let calls=0; const a=[1,,3], p=Object.create(Array.prototype);Object.defineProperty(p,"1",{get(){calls++;return 8}});Object.setPrototypeOf(a,p); const f=(...x)=>x.join(); [f(...a),[...a].join(),calls].join("|")',
  'let a=Array.from({length:256},(_,i)=>i), b=[0,...a,256]; function f(...r){return r.length+r[255]} [f(...a),b.length,b[256],b[257]].join()',
  // objects
  'let o={a:1,"b c":2,3:4,[1+1]:5,d(){return this.a},get e(){return 7},set e(v){print("set",v)}};o.e=3;[o.a,o["b c"],o[3],o[2],o.d(),o.e].join()', 'let a=1,b=2,o={a,b};o.a+o.b', 'let o={a:1};o.b=2;delete o.a;"a" in o||"b" in o&&Object.keys(o).join()', 'let o={__proto__:{z:1}};o.z+Object.keys(o).length', 'let o={};o[1.5]=1;o[-1]=2;o["01"]=3;o[1]=4;Object.keys(o).join()',
  'let o={a:{b:{c:5}}};o?.a?.b.c+(o.x?.y.z===undefined?"u":"d")', 'let o={f:null};o.f?.()', 'null.x', 'undefined.x', 'null.x=1', 'let o={};o.f()', 'let {a,b:{c=5,...r},...s}={a:1,b:{d:2,e:3},f:4};[a,c,JSON_(r),JSON_(s)].join();function JSON_(o){return Object.keys(o).map(k=>k+o[k]).join("")}', 'let [a,,b=3,...c]=[1,2,undefined,4,5];[a,b,c.length].join()', 'let a=1,b=2;[a,b]=[b,a];[a,b].join()', 'let o={};[o.x,o["y"]]=[1,2];o.x+o.y', 'let [x]=null', 'let {x}=null', 'let {}={}; [...["a","b"],..."cd"].join()', '({...{a:1},b:2,...null,..."hi"})[1]', 'for(const [k,v] of Object.entries({a:1,b:2}))print(k,v)', 'function f({a,b=2},[c]){return a+b+c}f({a:1},[3])',
  'let o={};for(let i=0;i<200;i++)o["k"+i]=i;let s=0;for(let i=0;i<200;i++)s+=o["k"+i];for(let i=0;i<190;i++)delete o["k"+i];s+Object.keys(o).join()', 'let o={x:1};Object.freeze(o);o.x=2;o.y=3;o.x+typeof o.y', '"use strict";let o=Object.freeze({x:1});o.x=2', 'let o={};Object.defineProperty(o,"h",{value:3});Object.keys(o).length+o.h', 'let p={x:1},o=Object.create(p);o.x++;[p.x,o.x,p.isPrototypeOf(o),o.hasOwnProperty("x")].join()', 'let a={},b={},o={};o[a]=1;o[b]=2;o[a]', 'let o={toString(){return "T"},valueOf(){return 4}};`${o}`+o+(o*2)', 'let o={[Symbol.toPrimitive](h){return h}};`${o}`+(o+"")+(+o)', 'let s=Symbol("d"),o={[s]:1};o[s]+Object.keys(o).length+s.toString()+s.description', 'Symbol()+1', 'typeof Symbol.iterator',
  // arrays
  'let a=[1,2,3];a.push(4,5);a.pop();a.unshift(0);a.shift();a.length+a.join("-")', 'let a=[];a[5]=1;a.length+"|"+a.join()+"|"+(3 in a)', 'let a=[1,2,3,4,5];a.length=2;a[4]=9;a.join()', '[3,1,10,2].sort().join()+[3,1,10,2].sort((a,b)=>a-b).join()', 'let a=[1,2,3,4,5];a.splice(1,2,"x","y","z").join()+a.join()', '[1,2,3,4].slice(1,-1).join()+[1,2].concat([3],4,[[5]]).length', '[1,2,3].indexOf(2)+[1,NaN].indexOf(NaN)+[1,NaN].includes(NaN)+[1,2,1].lastIndexOf(1)', '[1,2,3,4].filter(x=>x%2).map(x=>x*x).reduceRight((a,b)=>a+"-"+b)', '[1,2,3].some(x=>x>2)+""+[1,2,3].every(x=>x>2)+[1,2,3].find(x=>x>1)+[1,2,3].findIndex(x=>x>1)+[1,2,3].findLast(x=>x<3)', '[1,[2,[3,[4]]]].flat().length+[1,[2,[3,[4]]]].flat(Infinity).join()+[1,2].flatMap(x=>[x,x]).join()', '[1,2,3].reverse().join()+new Array(3).fill(7).join()+Array.from({length:3},(_,i)=>i*2).join()+Array.of(1,2).join()', '[..."ab"].entries().next().value.join()+[...[5,6].keys()].join()', '[1,2,3,4,5].copyWithin(0,3).join()+[1,2,3].at(-1)', 'new Array(-1)', '[].reduce((a,b)=>a)', 'let a=[1,2,3];a.x=5;let r="";for(let k in a)r+=k;r+a.length', 'let a=[1,2,3,4];a.forEach((x,i)=>{if(i==0)a.length=2;print(x)})', 'let a=[5,1,4];a.sort((x,y)=>{a.length=0;return x-y});a.length', 'let a=[1,2,3];a.map((x,i)=>{a[i+3]=x;return x}).length+a.length', 'let a=[[]];a[0]=a;a.join()+"!"', 'let a=[1,2,3];delete a[1];a.join()+a.length+(1 in a)', '[,1,,2].length+[,1,,2].join()', 'Array.isArray([])+""+Array.isArray({length:0})', 'Array.prototype.map.call("abc",x=>x+x).join()', 'Array.prototype.push.call({length:3,0:1},9)', 'let a=[];for(let i=0;i<3000;i++)a.push(i);let s=0;while(a.length)s+=a.shift();s', 'let a=[];a[400000000]=1;a.length',
  // classes
  'class A{constructor(x){this.x=x}get d(){return this.x*2}static s(){return "S"}m(){return "A"+this.x}}class B extends A{constructor(){super(4);this.y=1}m(){return super.m()+"B"}}let b=new B;[b.d,b.m(),A.s(),B.s(),b instanceof A,b.constructor.name].join()', 'class A{a=1;b=this.a+1;static c=5;#p=7;get p(){return this.#p}inc(){this.#p++;return this}static{this.z=this.c+1}["q"+1]=3}let x=new A;[x.a,x.b,A.c,x.inc().p,A.z,x.q1].join()', 'class A{}A()', 'class A{}class B extends A{}new B().constructor===B', 'class B extends Object{constructor(){}}new B', 'class A{constructor(){return {z:1}}}new A().z', 'let C=class N{static n(){return N.name}};C.n()+C.name', 'class A{static #x=1;static t(o){return #x in o}}A.t(A)+""+A.t({})', 'class E extends Error{constructor(m){super(m);this.name="E"}}try{throw new E("boo")}catch(e){print(e.name,e.message,e instanceof E,e instanceof Error,String(e))}', 'class A extends Array{sum(){return this.reduce((a,b)=>a+b,0)}}let a=new A;a.push(1,2,3);a.sum()+a.length', 'class A{get x(){return 1}}let a=new A;a.x=5;a.x', '"use strict";class A{get x(){return 1}}let a=new A;a.x=5', 'class A extends null{}typeof A', 'class A extends 5{}', 'function F(x){this.x=x}F.prototype.g=function(){return this.x};let f=new F(3);f.g()+(f instanceof F)', 'let o={__proto__:{m(){return "p"}},m(){return super.m()+"c"}};o.m()', 'class A{m(){return this}}let m=new A().m;m()===undefined', 'class A{constructor(){this.t=new.target.name}}class B extends A{}new B().t', 'class A{f=()=>this.v;v=8}let g=new A().f;g()',
  // exceptions
  'try{throw 5}catch(e){e}', 'try{null.f()}catch(e){print(e instanceof TypeError,e.name)}', 'try{try{throw 1}finally{print("in")}}catch(e){print("out",e)}', 'throw {a:1}', 'throw new RangeError("x")', 'new Error("m").message+new Error().message+Error("n")', 'let r="";for(let i=0;i<4;i++){try{if(i==1)continue;if(i==3)break;r+=i}finally{r+="f"}}r', 'try{throw 1}catch({x=2}){x}', 'function f(){throw new TypeError("t")}try{f()}catch(e){e.toString()}', 'let e=new Error("a",{cause:"c"});e.message', '(()=>{try{return "a"}finally{(()=>{try{throw 1}catch{}})()}})()', 'let n=0;for(const x of {[Symbol.iterator](){return {next(){return {value:++n,done:false}},return(){print("closed");return {}}}}}){if(x==3)break}n', 'let it={[Symbol.iterator](){return {next(){return {value:1}},return(){print("c");return{}}}}};let[a,b]=it;a+b', 'for(const x of 5);', 'try{for(const x of [1,2]){throw x}}catch(e){e}',
  // functions of functions
  'function f(a,b){return this.x+a+b}f.call({x:1},2,3)+f.apply({x:1},[2,3])+f.bind({x:1},2)(3)', 'let B=function(a,b){this.s=a+b}.bind(null,1);new B(2).s', '(function(){}).bind().name+(function(a,b,c){}).bind(0,1).length', 'function f(){}f+""', '(x=>x+1)+""', 'Function.prototype.toString.call(5)', '({}).toString()+[].toString()+Object.prototype.toString.call([])+Object.prototype.toString.call(null)', 'new (class{constructor(...a){this.n=a.length}})(...[1,2,3]).n',
  // much garbage, and much else
  'let k=[];for(let i=0;i<20000;i++){const o={i,s:"x"+i,a:[i]};if(i%100==0)k.push(o)}let s=0;for(const o of k)s+=o.i+o.s.length+o.a[0];s', 'let s="";for(let i=0;i<5000;i++)s+=i;s.length+s[7000]', 'let m={};for(let i=0;i<2000;i++)m["a"+i%50]=(m["a"+i%50]||0)+i;Object.keys(m).length+m.a7', 'let l=null;for(let i=0;i<10000;i++)l={n:l,i};let s=0;while(l){s+=l.i;l=l.n}s', 'function t(d){return d?{l:t(d-1),r:t(d-1)}:null}function c(n){return n?1+c(n.l)+c(n.r):0}c(t(12))', 'let f=[];for(let i=0;i<3000;i++)f.push(x=>x+i);f[2999](1)+f[0](1)', 'let a=1.5;for(let i=0;i<10000;i++)a=a*1.0001+0.5;a', 'let a=[];for(let i=0;i<100;i++)a.push(Math.sin?i:i);a.sort((x,y)=>y-x)[0]',
  '{function f(){return 1}}f()', '{let f=1;{function f(){}}f}', 'print(typeof g);{function g(){}}typeof g', '"use strict";{function f(){}}typeof f', 'let o={};[o["y"]]=[1];o.y', 'let p={},q={z:3};p.__proto__=q;p.z', 'let o={get a(){return 1},set a(v){}};Object.keys(Object.getOwnPropertyDescriptor(o,"a")).join()',
  // names, iterators that are left, strict code and other corners
  'let d=Object.getOwnPropertyDescriptor({get x(){return 1},set x(v){}},"x");d.get.name+"|"+d.set.name',
  'let k="foo",y=Symbol("de"),z=Symbol(),o={[k](){},[y](){},[z]:()=>{},0x10(){},[k+1]:function(){},get [k+2](){return 1}};[o.foo.name,o[y].name,o[z].name==="",o[16].name,o.foo1.name,Object.getOwnPropertyDescriptor(o,"foo2").get.name].join("|")',
  'class C{["m"+1](){}static get [Symbol.iterator](){return 1}f=()=>{};0xa(){}static name(){return 5}}[C.prototype.m1.name,new C().f.name,C.prototype[10].name,C.name(),Object.getOwnPropertyDescriptor(C,Symbol.iterator).get.name].join("|")',
  'let [x=function(){},y=class{}]=[],{z=()=>{},w:v=()=>{}}={};let q;({q=()=>1}={});[x.name,y.name,z.name,v.name,q.name].join("|")',
  'let r=[];function mk(){let i=0;return{[Symbol.iterator](){return this},next(){return{value:i++,done:i>5}},return(){r.push("R"+i);return{}}}}try{for(const x of mk()){if(x==2)throw "E"}}catch(e){r.push(e)}try{let[a,{b:{c}}]=mk()}catch(e){r.push(e.name)}function f(){for(const x of mk())for(const y of mk())throw "F"}try{f()}catch(e){r.push(e)}for(const x of mk()){try{throw 1}catch(e){}if(x==3)break}r.join()',
  'let r=[];let it={[Symbol.iterator](){return this},next(){r.push("n");throw "N"},return(){r.push("R");return{}}};try{for(const x of it);}catch(e){r.push(e)}let i2={[Symbol.iterator](){return this},next(){return{done:false}},return(){r.push("r");throw "bad"}};try{for(const x of i2)throw "T"}catch(e){r.push(e)}try{for(const x of i2)break}catch(e){r.push(e)}try{for(const x of i2){try{throw 1}finally{r.push("f")}}}catch(e){r.push(e)}r.join()',
  'let it={[Symbol.iterator](){return this},next(){return{done:false}},return(){return 5}};try{for(const x of it)break}catch(e){print(e.name)}it.return=5;try{let[a]=it}catch(e){print(e.name)}it.return=null;let[b]=it;b',
  'let r="";const it={[Symbol.iterator](){return this},n:0,next(){return{value:this.n++,done:false}},return(){r+="c";return{}}};function g(d){for(const x of it){if(d)g(d-1);else throw "deep"}}try{g(5)}catch(e){r+=e}r',
  '"use strict";function f(){arguments++}',
  '"use strict";eval=1',
  '"use strict";let eval',
  '"use strict";[arguments]=[1]',
  'switch(1){default:case 1:default:}',
  'arguments=5;arguments',
  'Object.defineProperty(Object.prototype,"ro",{value:1,configurable:true});Object.defineProperty(Object.prototype,"ac",{set(v){print("no")},configurable:true});let o={ro:2,ac:3};o.ro+o.ac+Object.keys(o).join()',
  'let o={get a(){return 1},a:2};o.a=5;o.a',
  '[0.999**-Infinity,1.1**Infinity,Infinity**1e-15,Infinity**-Infinity,(-Infinity)**1e-15,1**Infinity,(-Infinity)**3,(-Infinity)**-3,(-0)**-3,(-0)**3,(-2)**0.5,2**-1074,2**1024,(-2)**-3,1**1e300,(-1)**1e15,NaN**0,2**NaN].join()+Object.is((-Infinity)**-3,-0)',
  '(4**.5+4**-.5+9**1.5+2**10.5*2**.5).toFixed(9)',
  'Math.pow(2,"3")+Math.pow(2)',
  'let even={[Symbol.hasInstance](x){return x%2==0}};(2 instanceof even)+","+(3 instanceof even)',
  'try{1 instanceof {}}catch(e){print(e.name)}try{1 instanceof 1}catch(e){print(e.name)}',
  'let s=Symbol("s"),o={[s]:1,b:2,1:3};let p={...o},q=Object.assign({},o);[p[s],q[s],p.b,q[1],Object.getOwnPropertySymbols(p).length].join()',
  'let s=Symbol(),got,t=Object.freeze({set [s](v){got=v}});Object.assign(t,{[s]:2});got',
  'let r=[],o={};o.b=1;o[Symbol("q")]=2;o.a=3;let{...c}=o;Object.keys(c)+Object.getOwnPropertySymbols(c).length',
  'var p={a:1};Object.preventExtensions(p);let e=Object.preventExtensions({});[Object.isExtensible(p),Object.isFrozen(p),Object.isFrozen(e),Object.isSealed(e),Object.isFrozen(Object.freeze([1,2])),Object.isExtensible({})].join()',
  'if(1);else function bf(){}typeof bf',
  'if(1)function bg(){return 7}bg()',
  'var o,d;try{throw "x"}catch(e){for(var e="l";e!=="i";e="i")d=e;o=e}[o,d,e].join()',
  'let a=[1,2];Object.defineProperty(a,"length",{writable:false});for(const f of [()=>a.push(3),()=>a.unshift(0),()=>Object.defineProperty(a,2,{value:1})])try{f();print("no")}catch(e){print(e.name)}a[5]=1;a.join()',
  'let a=[1,2];Object.freeze(a);try{a.pop()}catch(e){print(e.name)}a.length',
  'let o={[Symbol.toPrimitive]:1};try{+o}catch(e){print(e.name)}let p={[Symbol.toPrimitive](h){return h}};`${p}`+(p+"")+(p*1)',
  'new Error("m",{cause:42}).cause+String("cause" in new Error("m",{}))',
  'Error.prototype.toString.call({})+Error.prototype.toString.call({name:"N",message:"M"})',
  'String(Symbol("d"))+Symbol.iterator.toString()+Symbol.species.description',
  'let bad={toString(){for(let i=0;i<300;i++)({a:[i]});return "ab"+[1,2].join("cd")}};let e=new TypeError(bad);e.message+String.prototype.charCodeAt.call(bad,{valueOf(){for(let i=0;i<300;i++)({a:"x"+i});return 1}})',
  "let a=[1,2,3,4],r=[];Object.defineProperty(a,\"2\",{value:99,configurable:false});try{Object.defineProperty(a,\"length\",{value:0});r.push(\"no\")}catch(e){r.push(e.name)}r.push(a.join());let b=Object.seal([1,2]);(function(){\"use strict\";try{b.length=0}catch(e){r.push(e.name)}})();r.push(b.length);a=[1,2,3];a.length=1;a.length=3;r.join(\"|\")+a",
  // jumps out of one branch of an if
  'let r=[];for(let i=0;i<4;i++){if(i==1)continue;else r.push("a"+i);if(i==2){break}else{r.push("b"+i)}r.push("c")}r.join()',
  'function f(n){while(1){if(n>5){break}else{n++;if(n==3)continue;else if(n==9)return "x"}n++}return n}[f(0),f(1),f(2),f(6)].join()',
  'let r="";for(const x of [1,2,3,4]){if(x&1){continue;r+="no"}else{r+=x}{if(x==4){break;r+="no"}}r+="."}r',
  'o:for(let i=0;;i++){for(let j=0;;j++){if(j>i)continue o;else if(i*j>5)break o;else;q=i*10+j}}var q;q',
  'function f(x){switch(x){case 1:if(x)break;else return 5;case 2:{return 2;x=7}default:if(x>5)return 9;else break;case 7:return 8}return x}[1,2,3,6,7].map(f).join()',
  'let r=[];for(let i=0;i<3;i++){try{if(i==1)continue;else r.push(i)}finally{if(i==2)break;else r.push("f")}}r.join()',
  'var check=0;while(function f(){}){if(typeof f==="function"){check=-1;break}else{check=1;break}}check',
  // hostile
  "(".repeat(16000), "((a,[".repeat(3000) + "`",
  'let a=[1,2,3];for(const x of a){if(a.length<20)a.push(x)}a.length', 'let o={get x(){delete o.x;return 1}};o.x+typeof o.x', 'let a=[1,2,3];Object.defineProperty(a,1,{get(){a.length=0;return 7}});a.map(x=>x).length+"|"+a.join()', 'let a=[1,2,3,4];a.splice({valueOf(){a.length=0;return 1}},2).length', 'let a=[];a.length=5;a[2]={toString(){a.length=0;return "z"}};a.join()', '('.repeat(5000), '['.repeat(3000), '('.repeat(20000) + '1' + ')'.repeat(20000), '{'.repeat(9000), 'a=>'.repeat(3000) + '1', '`${'.repeat(3000), '1' + '+1'.repeat(20000), 'x' + '.x'.repeat(5000), '-'.repeat(1001) + '1', '!'.repeat(9999) + '1', 'if(1)'.repeat(4000) + '1', 'let a="x";for(let i=0;i<40;i++)a+=a;a.length',
  'let o={};o.toString=o;try{o+1}catch(e){print(e.name)}', 'let p={};let q=Object.create(p);try{p.__proto__=q}catch(e){print(e.name)}', 'let a=[];a.length=2147483647;a.length', 'let a=[];a.length=2**32', 'let g={valueOf(){throw 7}};try{g*1}catch(e){e}', 'Object.prototype.zz=1;let r="";for(let k in{a:1})r+=k;r', 'Array.prototype[1]=5;[1,,3][1]', 'let f=()=>{f=null;return 1};f()+typeof f', 'Function.prototype.call.call(1)', '[].concat.apply([],new Array(1000)).length', 'print.call.call.call(print,1,2)', 'Object.keys(null)', 'let x={};x.__proto__=null;typeof x.toString', 'String(Object.create(null))',
  // the collector in steps: what was reachable when it began is moved into things made since (test/js262.js stress=1 steps=20 barrier=0 must fail here)
  'function f(n){let h=[],k=[],s=0;for(let i=0;i<n;i++){h.push({k:{v:i}});k.push({})}for(let r=0;r<3;r++)for(let i=0;i<n;i++){let a=r&1?k:h,b=r&1?h:k;b[i].k=a[i].k;a[i].k=null;for(let j=0;j<3;j++)[j]}for(const o of k)s+=o.k.v;return s}f(2000)',
  // Strict-mode errors are early even for code that is never called.
  'function f(){"use strict";delete x}print("no")',
  '"prior";"use strict";let public=1',
  'function f(eval){"use strict"}print("no")',
  'function f(arguments){"use strict"}print("no")',
  'function f(implements){"use strict"}print("no")',
  'function eval(){"use strict"}print("no")',
  'let f=function arguments(){"use strict"};print("no")',
  'function f(a=1){"use strict"}print("no")',
  'function f({a}){"use strict"}print("no")',
  'function f(...a){"use strict"}print("no")',
  'let f=(a=1)=>{"use strict"};print("no")',
  '"use strict";if(0)function f(){}',
  '"use strict";while(0)function f(){}',
  '"use strict";x:function f(){}',
  'function f(){"use strict";return 010}print("no")',
  'function f(){"use strict";return "\\1"}print("no")',
  '"\\1";"use strict";print("no")',
  '"use strict";({010:1});print("no")',
  '"use strict";let {public}=o',
  'class eval{}',
  '"use strict";({public:1}).public',
  'function f(a=1){return a}f()',
  'function f(){"prior";"use strict";return this===undefined}f()',
  'function f(){"use strict"+"";return this===undefined}f()',
  'function f(){"use strict"\n+"";return this===undefined}f()',
  'function f(){"use strict"\nreturn this===undefined}f()',
  'function f(){"use\\u0020strict";return this===undefined}f()',
  '"use strict";"\\0".length',
  'class C extends (delete x,Object){}',
  'class C{[delete x](){}}',
  '"use strict";delete this',
  '"use strict";if(0)async function f(){}',
  'function f(){var eval=function(){"use strict";return 1};return eval()}f()',
  'function f(){var arguments=function(){"use strict";return 2};return arguments()}f()',
  // indexed integer typed-array reads and packed pixel writes
  'function f(T,w){let a=new T(6),r=[];for(let j=0;j<2;j++)for(let i=0;i<3;i++)r.push(a[j*w+i]=i?65537:-300);return [Array.from(a),r]}[Int8Array,Uint8Array,Uint8ClampedArray,Int16Array,Uint16Array,Int32Array,Uint32Array,Float32Array,Float64Array].map(t=>f(t,3)).join(";")',
  'function put(a,k,v){return a[k]=v}const a=new Uint32Array(3);const v=[put(a, -0,9),put(a,1.5,4),put(a,1,4294967295),put(a,2.0,-8),put(a,-1,42),put(a,Infinity,3),put(a,NaN,7)];[Array.from(a),Object.keys(a),v].join(";")',
  'const a=new Uint8Array(2);let n=0;const v={valueOf(){return ++n}};for(const k of ["-0","-3.5","1.5","NaN","-Infinity","2147483647","1e+21","01","1.0","-0.0","1e21"])a[k]=v;[Object.keys(a),n,a[0],a[1],a["01"]===v].join(";")',
  'function put(a,k,v){a[k]=v}const a=[],k={toString(){return "x"}};put(a,2,3);put(a,2.5,4);put(a,-0,5);put(a,k,6);put(a,"-0",7);[a,a[2.5],a.x,a["-0"],Object.keys(a)].join(";")',
  'const b=new ArrayBuffer(64); const kinds=[Int8Array,Uint8Array,Uint8ClampedArray,Int16Array,Uint16Array,Int32Array,Uint32Array,Float32Array,Float64Array]; kinds.map(K=>{const a=new K(b,8,2), z=new K(b,64,0), other=new K(b,8,2);a[0]=1.5;return [a!==other,a.buffer===b,Object.getPrototypeOf(a)===K.prototype,a.byteOffset,a.byteLength,z.length,other[0]].join()}).join("|")',
  'const b=new ArrayBuffer(32); class Sub extends Uint32Array{};const a=new Sub(b,4,2), c=Reflect.construct(Uint32Array,[b,8,2],Sub);const seen=[];const off={valueOf(){seen.push("off");new Uint32Array(b,4,2);return 4;}}, len={valueOf(){seen.push("len");new Uint16Array(b,2,3);return 2;}}; const d=new Uint32Array(b,off,len);d[1]=33;returnView();function returnView(){return [a instanceof Sub,c instanceof Sub,a[1],c[0],d.length,seen].join("|")}',
  'const b=new ArrayBuffer(24); const f=(o,n)=>{try{const a=new Uint32Array(b,o,n);return a.byteOffset+":"+a.length}catch(e){return e.name}};[[0,undefined],[24,0],[24,1],[25,0],[1,1],[-1,0],[0,-1],[0,2147483647],[4.75,2.75],[-0,1],["8","2"]].map(([o,n])=>f(o,n)).join("|")',
  'function sample(a,i){return a[i]}const a=new Uint32Array([0,2147483647,2147483648,4294967295]);[sample(a,0),sample(a,1),sample(a,2),sample(a,3),sample(a,-1),sample(a,4),sample(a,0.5),sample(a,"2")].join()',
  'function sample(a,i){return a[i]}const kinds=[Int8Array,Uint8Array,Uint8ClampedArray,Int16Array,Uint16Array,Int32Array,Uint32Array,Float32Array,Float64Array];kinds.map(K=>sample(new K([-1]),0)).join()',
  'function pack(a,b){for(let i=0;i<a.length;i++){const v=a[i];b[i]=0xff000000|(v&0xff00)|((v&0xff)<<16)|((v>>>16)&0xff)}return Array.from(b).join()}pack(new Uint32Array([0xff0021f0,0x80564321,0x7fabcdef,0x0080ff01]),new Uint32Array(4))',
  // Each kind enters an independently compiled closure before switching the receiver.
  ...['Int8Array', 'Uint8Array', 'Uint8ClampedArray', 'Int16Array', 'Uint16Array',
    'Int32Array', 'Uint32Array', 'Float32Array', 'Float64Array'].map(kind => `
    const size = ${kind}.BYTES_PER_ELEMENT;
    const bytes = new ArrayBuffer(9 * size);
    let view = new ${kind}(bytes, size, 7);
    const read = i => view[i], write = (i, v) => view[i] = v, bits = (i, v) => view[i] = v | 0;
    bits(0, -257); write(1, 4294967295); write(2, 2147483648);
    write(3, -0); write(4, 1.5); write(5, 2.5); write(6, NaN);
    const checks = [], say = v => Object.is(v, -0) ? '-0' : String(v);
    for (let i = 0; i < 7; i++) checks.push(say(read(i)));
    for (const i of [-1, '1', '-0', 4.5, NaN, Infinity, 4294967296]) checks.push(say(read(i)));
    let coerced = 0;
    write(7, { valueOf() { coerced++; return 8; } });
    checks.push(write(-0, 1031), read(0), coerced);
    view = new ${kind}(bytes, 8 * size, 1);
    checks.push(say(read(1)), read(0));
    checks.join('|')
  `),
  // Direct typed-array stores keep the value of the assignment and all coercions.
  'function put(a,i,v){return a[i]=v}const a=new Uint32Array(8);const nums=[4294967295,4294967296,-4294967297,-0,2.75,1e40,NaN,Infinity];[nums.every((v,i)=>Object.is(put(a,i,v),v)),a.join()].join("|")',
  'function put(a,i,v){a[i]=v}const a=new Uint8ClampedArray(10);[0.5,1.5,2.5,253.5,254.5,255.5,-1,NaN,Infinity,-Infinity].forEach((v,i)=>put(a,i,v));a.join()',
  'function put(a,i,v){return a[i]=v}const kinds=[Int8Array,Uint8Array,Int16Array,Uint16Array,Int32Array,Uint32Array,Float32Array,Float64Array];kinds.map(K=>{const a=new K(2);put(a,1,-4294967295.75);put(a,0,2147483649.25);return a.join()}).join("|")',
  'function put(a,i,v){return a[i]=v}let calls=0;const v={valueOf(){calls++;return 12}}, a=new Uint16Array(1);const same=put(a,0,v)===v;put(a,9,v);put(a,.5,v);put(a,"0",14);let errors=0;for(const t of [3n,Symbol()])try{put(a,0,t)}catch(e){errors+=e instanceof TypeError}const o={set 0(x){this.x=x}};put(o,0,v);[same,calls,errors,a[0],o.x===v].join()',
  'function m(c,x){return [(c?x&0xff000000:0xff000000)|0x123456,(c?0x90000000:-0)>>>0,(c?0x100000001:x)^0x100000002, x<<(c?4294967297:1.5)].join()}[m(true,0x80000000),m(false,-1)].join("|")',
  'let log="";const a={valueOf(){log+="a";return 12}}, b={valueOf(){log+="b";return 13}};function f(c){return (c?a:0xff000000)|b}[f(true),f(false),log].join()',
  'function weird(c,x){return ((c?(1e100):(false?0x80000000:-0))>>>0)+(x&0xffffffff)}let mixed;try{(false?0:0xffffffff)|1n}catch(e){mixed=e.name}[weird(true,1),weird(false,1),mixed,Object.is(false?1:-0,-0),(4294967295>>>0)].join()',
  // Reuse one call site while private property tables grow or change.
  'function read(o){return o.key} const a={key:11},b={key:12},x=Object.create(a),y=Object.create(x);const r=[read(x),read(x),read(y)];Object.setPrototypeOf(x,b);r.push(read(y),read(x));const z=Object.create(a);r.push(read(z),read(z));Object.setPrototypeOf(z,b);r.push(read(z));r.join()',
  'function set(o,x){o.k=x;return o.k} function lit(x){return {k:x}.k} const r=[set({},1),lit(2)],o={};Object.defineProperty(Object.prototype,"k",{set(x){r.push("set"+x)},get(){return 3},configurable:true});r.push(lit(4),set(o,5));delete Object.prototype.k;r.push(set({},6));r.join()',
  'function make(i){return {a:{i},b:i,c:"s"+i,d:[i],e:i,f:i,g:i,h:i}} function set(o,i){o.a={i};o.h={i}} let r=0;for(let i=0;i<240;i++){const o=make(i);set(o,i+1);r+=o.a.i+o.b+o.h.i+o.d[0]}r',
  ...[
    'const a=make(2),b=make(5);r.push(get(a),get(b));set(a,7);r.push(get(a),get(b));delete a.x;r.push(get(a));a.x=8;r.push(get(a))',
    'const a=make(4);r.push(get(a));set(a,8);Object.defineProperty(a,"x",{get(){return 10},set(v){r.push(v+1)}});r.push(get(a));set(a,19);r.push(get(a))',
    'const a=make(2);r.push(get(a));set(a,11);Object.defineProperty(a,"x",{writable:false});try{set(a,9)}catch(e){r.push(e.name)}r.push(get(a))',
    'const a=make(2);delete a.x;r.push(get(a));a.x=9;r.push(get(a));delete a.x;Object.setPrototypeOf(a,{x:17});r.push(get(a));a.x=25;r.push(get(a))',
    'const a=make(3);r.push(get(a));const b=Object.create(a);r.push(get(b));set(a,8);r.push(get(b));delete a.x;r.push(get(b));Object.defineProperty(a,"x",{get(){return this.n}});b.n=2;r.push(get(b))',
    'const a=make(7);r.push(get(a));set(a,5);for(let i=0;i<158;i++)delete a["k"+i];for(let i=0;i<500;i++)a["b"+i]=i;r.push(get(a));set(a,43);r.push(a.x,a.b499)',
    'const a=make(3);delete a.x;const p={get x(){return this.k2}};Object.setPrototypeOf(a,p);r.push(get(a));Object.defineProperty(a,"x",{value:17});r.push(get(a))',
    'const a=make(3);set(a,4);Object.freeze(a);try{set(a,15)}catch(e){r.push(e.name)}r.push(get(a))',
  ].map(body => 'function make(v){const a={};for(let i=0;i<160;i++)a["k"+i]=i;a.x=v;return a}function get(a){return a.x}function set(a,v){"use strict";a.x=v}const r=[];' + body + ';r.join()'),
  'function f(x){return ["alpha","beta","x"].includes(x)}const p=Array.prototype,prev=p.includes,r=[f("x")];p.includes=()=>7;r.push(f("x"));p.includes=prev;r.push(f("z"));delete p.includes;try{f("x")}catch(e){r.push(e.name)}Object.defineProperty(p,"includes",{get(){r.push("g");return prev},configurable:true});r.push(f("x"));Object.defineProperty(p,"includes",{value:prev});r.push(f("x"));r.join()',
  'const log=[];const s={toString(){log.push("s");return "ab"}};const t={get [Symbol.match](){log.push("m");return false},toString(){log.push("t");return "b"}};const n={valueOf(){log.push("n");return 1}};[String.prototype.startsWith.call(s,t,n),log.join(),"ab".startsWith("a",undefined),"ab".includes("b",1),"ab".indexOf("b",Infinity),"ab".substring(-1,1)].join()',
  'class Other extends RegExp{exec(s){return null}}const a=new Other("a"),b=/a/,c=Object.create(RegExp.prototype);[b.test("a"),a.test("a"),b.test("a"),a instanceof Other,Object.getPrototypeOf(b)===RegExp.prototype].join()',
  'function invoke(f,o,a){return f.apply(o,a)}function f(a,b,c,d){"use strict";return [this,arguments.length,a,b,c,d].join(":")} [null,undefined,[],[9],[8,7],[6,5,4],[3,2,1,0],[1,2,3,4,5]].map(a=>invoke(f,42,a)).join("|")',
  'function get(a,b,c){return b}const a=[1,,3];Array.prototype[1]=77;let r=get.apply(null,a);delete Array.prototype[1];[r,get.apply(null,a),a[1]].join()',
  'let log="";function f(x){log+="f";return this.n+x}Object.defineProperty(f,"apply",{get(){log+="g";return Function.prototype.apply},configurable:true});const a=f.apply((log+="t",{n:2}),(log+="a",delete f.apply,[3]));f.apply=function(t,a){log+="r";return a};const b=f.apply(null,[4]);[a,b[0],log].join()',
  'let i=0;const a=[1,2];Object.defineProperty(a,0,{get(){i++;a[1]=6;return 8}});function g(x,y){return x+y}const f=g.bind(null);[f.apply(null,a),i,g.apply(null,new Uint8Array([3,4]))].join()',
  'function relay(...a){const fn=function(x,y){"use strict";return [this,x,y].join()};if(a[0])a[1]=11;return fn.apply(8,a)}[relay(9,2),relay(0,5)].join(":")',
  'function f(a){return a}function run(x){return f.apply(null,x)}let s=run([1]);try{run(1)}catch(e){s+=e.name}try{run({get length(){throw Error("test")}})}catch(e){s+=e.message}s+run([7])',
  // A decimal token with a suffix or missing digits still goes through full numeric lexing.
  '"use strict";01;2', 'var x=01;[x,2,(function(){"use strict";return 3})()].join()',
  '123π', '2147483647é', '1e+', '0x', '1n2',
  // Direct indexed argument reads and the cases which need the real object.
  'function f(a,b,c,d){return arguments[0]+arguments[2]+arguments[3]}[f(1,2,3,4),f(1,2,3,4,5)].join()',
  'function f(a){a=12;return arguments[0]}[f(1),f(undefined)].join()',
  'function f(a){"use strict";a=12;return arguments[0]}[f(1),f(undefined)].join()',
  'function f(a){return arguments[3]}[f(1,2,3,4),f(1,2,3,4,5),f(1)].join()',
  'function f(a){return arguments[0]}Object.defineProperty(Object.prototype,"0",{configurable:true,get(){return Object.prototype.toString.call(this)}});let r=f(),u=f(undefined),v=f(3);delete Object.prototype[0];[r,u,v].join()',
  'function f(a){let x=arguments;x[0]=5;arguments[1]=8;return [arguments[0],x[1],x]}let [a,b,x]=f(1,2);x[0]=9;[a,b,x[0],x.length].join()',
  'function f(a){"use strict";arguments[0]=5;const b=a;a=9;return [b,arguments[0],a,delete arguments[0],arguments[0]].join()}f(1)',
  'function f(a){arguments={0:7};return arguments[0]}f(1)',
  'function f(a){return arguments[0]()}f(function(){return this[1]},9)',
  'function f(a){return arguments[0]?.()}f(function(){return this[1]},9)',
  'function f(a){return arguments[0]`p`}f(function(s){return this[1]+s[0]},9)',
  'function f(a){const g=()=>arguments[0];return g}f(7)()',
  'function f(a){"use strict";const change=()=>a=9;change();return [a,arguments[0]].join()}f(1)',
  'function f(a){"use strict";a={n:9};for(let i=0;i<100;i++)({x:[i]});return arguments[0].x[0]}f({x:[42]})',
  'globalThis.eval=()=>5;function f(a){"use strict";return arguments[0]+eval("1")}f(7)',
  'function f(a=3){a=5;return arguments[0]}[f(1),f()].join()',
  'function f(arguments){return arguments[0]}function g(a){let v=arguments[0];{const arguments=[8];return v+arguments[0]}}[f({0:7}),g(2)].join()',
  'function f(a){delete arguments[0];return arguments[0]}f(1)',
  'function f(a){[arguments[0]]=[9];return arguments[0]}function g(){for(arguments[0] of [7,8]);return arguments[0]}[f(1),g(2)].join()',
  'function target(...values){return this.label+":"+values.join()}function wrapper(a,b,...rest){return target.apply(this,rest)}const receiver={label:"ok"};[wrapper.call(receiver),wrapper.call(receiver,1),wrapper.call(receiver,1,2),wrapper.call(receiver,1,2,3),wrapper.call(receiver,1,2,3,4),wrapper.call(receiver,1,2,3,4,5)].join("|")',
  'let saved,count=0;function target(){return "ordinary"}function wrapper(...r){return target.apply(this,r)}const receiver={label:"seen"};const ordinary=wrapper.call(receiver,1);Object.defineProperty(target,"apply",{get(){count++;return function(t,a){saved=a;a[0]=9;return t.label}}});[ordinary,wrapper.call(receiver,2,3),count,saved.join()].join("|")',
  'function recv(){return this.v+"-"+arguments.length+"-"+Array.prototype.join.call(arguments)}function send(a,b,...rest){return [a,b,recv.apply(this,rest)].join(":")}const t={v:9,send};[t.send(),t.send(1),t.send(1,2),t.send(1,2,3),t.send(1,2,3,4),t.send(1,2,3,4,5),t.send(1,2,3,4,5,6),t.send(1,2,3,4,5,6,7)].join("|")',
  'function recv(...a){return a}function pass(...r){return recv.apply(this,r)}const a={},b=pass(a,undefined,null,a);const first=b[0]===a&&b[3]===a&&1 in b;recv.apply=function(t,v){v[1]=7;return v};const c=pass(1,2,3,4);[first,b.length,c.length,c.join(),pass().length].join("|")',
  'function access(a,i,v){if(!a)a=new Uint32Array(2);const before=a[i];a[i]=v|0;const after=a[i];return [before,after,typeof after,after+1].join()}const bytes=new ArrayBuffer(16),u=new Uint32Array(bytes,4,2);u[0]=0x80000000;u[1]=0xfffffffe;[access(u,0,-1),access(u,1,0x80000000),access(u,-1,3),access(u,2,9),access(u,0.5,4),access(new Float64Array(2),1,-3),access(new Uint16Array(2),1,-1),access(["ordinary"],0,9)].join("|")',
  'function access(a,i,v){"use strict";if(!a)a=new Uint32Array(1);const x=a[i];a[i]=v|0;return x}let log="";const p=new Proxy({0:5},{get(t,k){log+="g"+k;return t[k]},set(t,k,v){log+="s"+k;return Reflect.set(t,k,v)}});const viaProxy=access(p,0,8);let caught;try{access(Object.freeze([1]),0,8)}catch(e){caught=e.name}const a=new Uint32Array([4294967295]);Object.setPrototypeOf(a,null);[viaProxy,p[0],log,caught,access(a,0,-2),a[0]].join()',
  // Two receiver shapes keep independent locations at one read, write and method call.
  `const a={x:0, m(){return this.x}}, b=Object.create({m(){return this.x+100}});
   b.a=1; b.b=1; b.c=1; b.d=1; b.e=1; b.x=0;
   function get(o){return o.x} function write(o,v){o.x=v} function call(o){return o.m()}
   let sum=0;
   for(let i=0;i<300;i++){const o=i&1?b:a;write(o,i);sum+=get(o)+call(o)}
   [sum,a.x,b.x].join()`,
  // Mutating either holder invalidates an inherited alternate, including misses.
  `const p={x:2}, q={x:7}, g=Object.create(p), h=Object.create(q);
   g.kind=1; h.other=2;
   function get(o){return o.x}
   for(let i=0;i<100;i++){get(g);get(h)}
   Object.defineProperty(p,"x",{get(){return this.kind+8},configurable:true});
   const first=[get(g),get(h)]; delete q.x;
   for(let i=0;i<100;i++){get(g);get(h)}
   const missing=get(h); q.x=19; Object.setPrototypeOf(g,q);
   [first.join(),missing===undefined,get(g),get(h)].join("|")`,
  // A cached write still respects mutation to a getter, setter, or frozen slot.
  `const a={x:1},b={tag:0,x:2};
   function set(o,v){"use strict";o.x=v;return o.x}
   for(let i=0;i<100;i++){set(a,i);set(b,i+1)}
   let logged=0;Object.defineProperty(a,"x",{get(){return logged},set(v){logged=v+3}});
   Object.freeze(b);let error;
   try{set(b,71)}catch(e){error=e.name}
   [set(a,5),b.x,error].join()`,
  // Short-lived receiver shapes, overflowing slots and live values across GC.
  `const p={x:11}, q={x:17};function read(o){return o.x}
   let sum=0;
   for(let i=0;i<90;i++){
     let a=Object.create(p), b=Object.create(q);
     a["a"+i]=i;b["b"+i]=i;
     sum+=read(a)+read(b)+read(a)+read(b);
     if(i%9===0){a=null;b=null;if(typeof gc==="function")gc();for(let j=0;j<64;j++)({fresh:[i,j]})}
   }
   const a={x:{n:0}}, b={tag:0,x:{n:1}};
   function store(o,v){o.x=v}
   for(let k=0;k<85;k++){const o=k&1?a:b;store(o,{n:k});if(k%11===0&&typeof gc==="function")gc()}
   [sum,read(a).n,read(b).n].join()`,
  // New objects share layouts while each keeps ordinary Object.create semantics.
  `let gets=0, p={inherited:9}, q=new Proxy(p,{get(t,k,r){gets++;return Reflect.get(t,k,r)}});
   const parent=Object.create(q), none=Object.create(null,{x:{value:5,enumerable:true}});
   const a=Object.create(p,{own:{get(){return this.inherited+2}}}), b=Object.create(p);
   function read(o){return o.inherited} function method(o){return o.own}
   for(let i=0;i<80;i++){read(parent);read(a);method(a)}
   const old=read(b);Object.setPrototypeOf(a,none);p.inherited=12;p=null;if(typeof gc==="function")gc();
   let invalid;try{Object.create(4)}catch(e){invalid=e.name}
   [old,read(b),read(parent),gets,method(a)!==method(a),none.x,
    Object.keys(none).join(),Object.getPrototypeOf(none)===null,invalid].join()`,
  // A map over views must keep sequential aliasing, the final index and the unsigned last read.
  `function map(a,b,n,base,i){
     let t=23;
     for(;i<n;i++){t=a[i];b[base+i]=((t>>33)^(t<<40))|(t>>>23)}
     return [i,t,b.join("/")].join()
   }
   const a=new Uint32Array([0x87654321,0,15,0xffff0000,0x80000000,0xffffffff]);
   const b=new Uint32Array(9), c=new Uint32Array(a);
   [map(a,b,6,1,1),map(a,b,0,1,0),map(a,b,3,1,0),map(a,b,6,2,4),
    map(c,c,5,1,0),map(a,b,8,2,0),map(a,b,4,-1,0),
    map(a,b,4,0,-1),map(a,b,4.5,0,0),map(a,new Uint8Array(7),6,0,0),
    map(new Uint16Array(a),b,6,1,0),map([1,7,-6,8],[],4,0,0)].join("|")`,
  // A cached flag can change between calls. A getter must still run once per element.
  `const x=new Uint32Array([3,19,43,7,98,131,21,0xefffffff]), y=new Uint32Array(8);
   function mix(a,b,n,o){
     for(let i=0;i<n;i++){const t=a[i];b[i]=(o.keep?t&15:t>>>4)^(t<<9)}
     return b.join()
   }
   let reads=0;const proto={}, p=Object.create(proto), q={keep:true};
   const go=o=>mix(x,y,8,o), r=[go(q),go(q)];
   q.keep=false;r.push(go(q),go(p),go(p));proto.keep=true;r.push(go(p),go(p));
   proto.keep=false;r.push(go(p));delete proto.keep;r.push(go(p),go({keep:1}));
   Object.defineProperty(proto,"keep",{get(){x[reads+1]=reads;return ++reads&1}});
   r.push(go(p),reads);r.join("|")`,
  // A modified local cannot also be hoisted as the loop limit or destination offset.
  `function changing(a,b,n){let i=0;for(;i<n;i++){n=a[i];b[i]=n^3}return [i,n,b.join()].join()}
   function offsets(a,b,n){for(let i=0;i<n;i++){const t=a[i];b[t+i]=t&7}return b.join()}
   const a=new Uint32Array([2,1,2,1,2,1,2,1]),b=new Uint32Array(10);
   [changing(a,b,8),offsets(a,b,8)].join("|")`,
  // Strict forwarding reads the current function and apply property on every call.
  `"use strict";(function(){
     function target(a,b,c,d){return [this.x,arguments.length,a,b,c,d].join("-")}
     function relay(...args){return target.apply(this,args)}
     const r={x:9,relay}, log=[r.relay(1),r.relay(),r.relay(1,2,3,4),r.relay(1,2,3,4,5,6,7,8)];
     const old=target;
     target=function(){return "next"+this.x+arguments.length};
     log.push(r.relay(1,2),r.relay(4));
     let reads=0;Object.defineProperty(target,"apply",{configurable:true,get(){
       reads++;return function(obj,args){return [obj.x,this===target,args.join("."),Array.isArray(args)].join("/")}
     }});
     log.push(r.relay(4,5),r.relay(),reads);
     delete target.apply;log.push(r.relay(1,2,3));target=old;
     log.push(r.relay(42));if(typeof gc==="function")gc();log.push(r.relay(8));
     return log.join("|")
   })()`,
  `"use strict";(function(){
     function target(x){if(x==="error")throw new Error("message");this.z=x;return this}
     function relay(...a){return target.apply(this,a)}
     let o={relay},log=[o.relay(2)===o,o.z,new relay(11).z];
     try{o.relay("error")}catch(e){log.push(e.message)}
     let a=Function.prototype.apply;
     try{Function.prototype.apply=function(r,x){return this===target?x.length+12:0};
       log.push(o.relay(3,4,5,6,7))}
     finally{Function.prototype.apply=a}
     log.push(o.relay(3)===o,o.z);
     target=null;try{o.relay()}catch(e){log.push(e.name)}
     return log.join()
   })()`,
  `"use strict";(function(){
     function mk(fn){
       const captured=fn;
       function same(...args){return captured.apply(this,args)}
       function bare(...args){return captured.apply(undefined,args)}
       function empty(...args){return captured.apply(null,args)}
       return {same,bare,empty,n:5}
     }
     function f(a){return [this===null?"null":this===undefined?"undefined":this.n,a,arguments.length].join("/")}
     const o=mk(f),p=mk(function(x){return x+1});
     let r=[o.same(13),o.same(4),o.bare(11),o.bare(21),o.empty(2),o.empty(3,4,5,6,7,8),
       p.same(12),p.bare(20),p.empty(34),o.same(17)];
     function uninitialized(...args){return later.apply(this,args)}
     try{uninitialized(4)}catch(e){r.push(e.name)}
     const later=f;
     r.push(uninitialized(13),uninitialized(11));
     return r.join("|");
   })()`,
  // Short returns may bypass frame setup only for checks that cannot invoke user code.
  `"use strict";(function(){
     function sum(x,y){return x+y}
     function sub(x,y){return x-y}
     function bits(x,y,k,t){return ((x+y+this.bias)^k)+t|0}
     function shr(x,n){return x>>>n}
     let a={bias:41,bits}, calls=0, log=[sum(4,3),sub(4,3),sum(2147483647,1),sub(-2147483648,1),
       sum(1,0.75),sum(7,"x"),sum(4),sub(9,1,3),shr(-1,0),shr(-2,1),shr(1,32)];
     for(let k of [42,0x87654321,0xffffffff,-2.9,1e30,Infinity,NaN])
       log.push(a.bits(19,7,k,12));
     const key={valueOf(){calls++;return 0xffffffff}};
     log.push(a.bits(1,2,key,3),calls,a.bits(1,2,3,4));
     Object.defineProperty(a,"bias",{get(){calls++;return 42},configurable:true});
     log.push(a.bits(1,2,3,4),calls);
     delete a.bias;Object.setPrototypeOf(a,{bias:43});
     log.push(a.bits(1,2,3,4),a.bits(6,3,0x87654321,8));
     return log.join("|")
   })()`,
  `"use strict";(function(){
     function mix(a,b,c,d){return ((a+b)^c)+d|0}
     function shift(a,b,c){return ((a<<b)&255)|(c>>1)}
     function higher(a,b){return a+b+2}
     function asBits(a,b){return ((a>>>0)+b-5)|0}
     function asNumber(a,b){return (a>>>0)+b-5}
     function asUnsigned(a,b){return (a+b)>>>0}
     function early(a,b){return a+b; return a|b}
     const log=[];
     for(let i=0;i<3;i++){
       log.push(mix(0x7fffffff,1,3,1),mix(0,0,0xffffffff,-2147483648));
       log.push(shift(127,-1,-9),shift(3,2.7,160),higher(4,5),higher("x",5));
       log.push(asBits(-1,6),asNumber(-1,6),asUnsigned(2147483647,5),early(2147483647,1));
       log.push(asBits(-2,1.8),asBits(-2,"4"),asNumber(-2,"4"),mix(2,1.6,-0.2,3.9));
     }
     try{mix(1,2,Symbol(),4)}catch(e){log.push(e.name)}
     try{shift(1n,2,3)}catch(e){log.push(e.name)}
     return log.join(",")
   })()`,
  // Primitive prototype IC hits, misses, and epoch invalidation across numbers, booleans, and strings.
  `"use strict";(function(){
     function getThen(v){return v.then}
     function getMethod(v){return v.toFixed}
     const log=[];
     for(const v of [1, 2, 1.5, NaN, true, false, "hi", "world", {then:7}, {a:1}])
       log.push(getThen(v));
     log.push(typeof getMethod(12), typeof getMethod(3.5));
     Number.prototype.then=42; Boolean.prototype.then=99; String.prototype.then="s";
     log.push(getThen(1), getThen(2.5), getThen(true), getThen("abc"));
     Object.defineProperty(Number.prototype,"then",{configurable:true,get(){return this+1}});
     log.push(getThen(5));
     delete Number.prototype.then; delete Boolean.prototype.then; delete String.prototype.then;
     log.push(getThen(5), getThen(false), getThen("abc"), "abc".length, "abc"[1]);
     return log.join("|")
   })()`,
  // Specialized typeof-literal comparisons cover all 8 tags, negation, reversed operands, and undeclared globals.
  `"use strict";(function(){
     const vals=[undefined,null,true,0,1.5,"s",Symbol("k"),()=>{},{},[],10n];
     const tags=["undefined","boolean","number","string","symbol","function","object","bigint","other"];
     function check(v){
       return [
         typeof v==="undefined", typeof v==="boolean", typeof v==="number", typeof v==="string",
         typeof v==="symbol", typeof v==="function", typeof v==="object", typeof v==="bigint",
         "function"===typeof v, typeof v!=="object", typeof v=="number", typeof v!="string",
         typeof v==="other"
       ].map(b=>b?1:0).join("");
     }
     const r=vals.map(check);
     r.push(typeof neverDeclaredXYZ==="undefined", "undefined"===typeof neverDeclaredXYZ, typeof neverDeclaredXYZ!=="function");
     return r.join("|")
   })()`,
  // Postfix property/element updates in statement and expression position, plus BigInt and try/catch recovery.
  `"use strict";(function(){
     const o={n:10,b:3n}, a=[5,2n];
     function dec(x){x.n--;x.b--;return [x.n,x.b].join("/")}
     function post(x){const old=x.n--, oldb=x.b++; return [old,x.n,oldb,x.b].join("/")}
     function elem(arr,i){arr[i]--;return arr[i]}
     function guarded(fn,x){
       let r=0;
       try{
         o.n++;
         r=fn(x);
         if(r&&typeof r.then==="function")return "thenable";
         o.n--;
         return r;
       }catch(e){
         o.n--;
         return "caught:"+e.message;
       }
     }
     const list=s=>["gpu_gl_call","dx_trace","gdi_surface_create","gdi_surface_upload","gdi_surface_attach","get_ticks"].includes(s);
     const names=["gpu_gl_call","get_ticks","gdi_surface_attach","gdi_surface_update","mem_read","win_event","dx_trace","αβγ",""];
     return [
       dec(o), post(o), elem(a,0), elem(a,1),
       guarded(v=>v*2, 21),
       guarded(v=>{throw new Error("boom"+v)}, 7),
       guarded(()=>({then(){}}), 0),
       o.n,
       names.map(n=>list(n)?1:0).join(""),
       ["αβ","cd"].includes("α"+"β"),
       ["ab","cd"].includes(("a"+"b").repeat(1))
     ].join("|")
   })()`,
  // startsWith literal specialization, 10..15-arg virtual rest/array apply, Latin-1 indexOf, OWN/LOOKUP fast paths.
  `"use strict";(function(){
     const sw = x => x.startsWith("math_");
     const swEmpty = x => x.startsWith("");
     const swWide = x => x.startsWith("αβ");
     const custom = { startsWith(p){ return "custom:" + p } };
     let nullErr = 0;
     try { sw(null) } catch(e) { nullErr = 1 }
     const origSW = String.prototype.startsWith;
     let overridden;
     try {
       String.prototype.startsWith = function(p){ return "ov:" + this + ":" + p };
       overridden = sw("math_sin");
     } finally { String.prototype.startsWith = origSW }
     const sum = (...xs) => xs.reduce((a,b)=>a+b, 0);
     function fwd(fn, ...args){ return fn.apply(null, args) }
     const arr15 = [1,2,3,4,5,6,7,8,9,10,11,12,13,14,15];
     const arr16 = arr15.concat([16]);
     const hay = "hello_math_sin_world_math_cos";
     const base = { a: 1, get g(){ return 77 } };
     for (let i = 0; i < 16; i++) base["p" + i] = i * 3;
     delete base.p5;
     const mid = Object.create(base);
     mid.m = 42;
     const leaf = Object.create(mid);
     const boxed = new String("abcd");
     function uncomp(){}
     const pxy = new Proxy({ k: 9 }, { get(t, k){ return t[k] + 1 } });
     return [
       sw("math_sin"), sw("math_"), sw("mat"), sw("xmath_"), sw(("ma"+"th_").repeat(1)+"cos"),
       swEmpty("abc"), swEmpty(""), swWide("αβγ"), swWide("α"+"βγ"),
       sw(custom), nullErr, overridden, sw("math_cos"),
       (null)?.startsWith("a"),
       fwd(sum, 1,2,3,4,5,6,7,8,9,10),
       fwd(sum, 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15),
       fwd(sum, 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16),
       sum.apply(null, arr15), sum.apply(null, arr16),
       hay.indexOf("math_"), hay.indexOf("math_", 7), hay.indexOf("missing"), hay.indexOf("", 5), hay.indexOf("x", 99),
       "αβγδ".indexOf("βγ"),
       leaf.a, leaf.m, leaf.p12, leaf.p5, leaf.g, boxed.length, typeof uncomp.prototype, pxy.k
     ].join("|")
   })()`,
  // Overflow property inline GET/SET, ++/--/-///%/-x/~x fast paths on %ANY with int/double/BigInt transitions.
  `"use strict";(function(){
     const o = {};
     for (let i = 0; i < 16; i++) o["k" + i] = i;
     const inc = x => ++x.k12;
     const dec = x => x.k12--;
     const sub = (a, b) => a - b;
     const div = (a, b) => a / b;
     const rem = (a, b) => a % b;
     const neg = x => -x;
     const inv = x => ~x;
     let r = [];
     for (let i = 0; i < 4; i++) { r.push(inc(o), dec(o), o.k12); }
     const b = { k12: 10n };
     r.push(inc(b), dec(b), b.k12);
     const d = { k12: 1.5 };
     r.push(inc(d), dec(d), d.k12);
     r.push(sub(10, 3), sub(10n, 3n), sub(2147483647, -5));
     r.push(div(10, 4), div(10n, 3n), rem(17, 5), rem(17n, 5n));
     r.push(neg(5), neg(0), neg(-2147483648), neg(5n), inv(5), inv(5n), inv(1.9));
     return r.join("|");
   })()`,
  // Uint32Array & integer TypedArray double-store fast paths (T!, and U32-AT!,): all ES edge cases.
  `"use strict";(function(){
     const vals = [0x80000000, 0xFF666666, 0xFFFFFFFF, 4294967295.9, 4294967296.0, -1, -0.0, NaN, Infinity, -Infinity, 9007199254740992, -9007199254740992, 1e40, -1e40, 0, 42, -2147483648, -2147483649];
     function storeSampled(dst, src) {
       let same = true;
       for (let i = 0; i < src.length; i++) {
         const v = src[i];
         if (!Object.is(dst[i] = v, v)) same = false;
       }
       return same;
     }
     function storeDReg(dst, x) {
       const d = x + 0.5;
       dst[0] = d;
       dst[1] = 0xFF666666;
       dst[2] = 4294967295.9;
       dst[3] = 4294967296.0;
       dst[4] = -0.0;
       dst[5] = NaN;
       dst[6] = Infinity;
       dst[7] = -Infinity;
       return Array.from(dst).join();
     }
     function storeU32Site(a, i, v) {
       if (!a) a = new Uint32Array(1);
       return a[i] = v;
     }
     const u32 = new Uint32Array(vals.length);
     const ok1 = storeSampled(u32, vals);
     const u32b = new Uint32Array(8);
     const ok2 = storeDReg(u32b, 0xFF666665);
     const u32c = new Uint32Array(vals.length);
     const arr = new Array(vals.length).fill(0);
     let ok3 = true;
     for (let i = 0; i < vals.length; i++) {
       if (!Object.is(storeU32Site(u32c, i, vals[i]), vals[i])) ok3 = false;
       storeU32Site(arr, i, vals[i]);
     }
     const other = [Int8Array, Uint8Array, Uint8ClampedArray, Int16Array, Uint16Array, Int32Array].map(K => {
       const a = new K(vals.length);
       storeSampled(a, vals);
       return Array.from(a).join();
     }).join(";");
     return [ok1, u32.join(), ok2, ok3, u32c.join(), Object.is(arr[6], -0), Number.isNaN(arr[7]), other].join("|");
   })()`,
  // Guarded palette copy loops (PAL-EMIT) + Uint16Array/Uint8Array/Int32Array indexing, bailout, aliasing, and OOB/type-switch safety.
  `"use strict";(function(){
     const COLOURS = new Uint32Array(16);
     for (let i = 0; i < 16; i++) COLOURS[i] = (0xFF000000 | (i * 0x111111)) >>> 0;
     function copyParam(pixels, pal, s, n) {
       let i = 0;
       for (; i < n; i++) pixels[i] = pal[s[i]];
       return [i, pixels[0], pixels[n - 1] ?? -1].join(",");
     }
     function copyConst(pixels, pal, s) {
       for (let i = 0; i < 20; i++) pixels[i] = pal[s[i]];
       return pixels.join(",");
     }
     function copyOffset(pixels, pal, s, base, n) {
       for (let i = 0; i < n; i++) pixels[base + i] = pal[s[i]];
       return pixels.join(",");
     }
     const s16 = new Uint16Array(20), s8 = new Uint8Array(20);
     for (let i = 0; i < 20; i++) { s16[i] = i & 15; s8[i] = (19 - i) & 15; }
     const p1 = new Uint32Array(20), p2 = new Uint32Array(20), p3 = new Uint32Array(24);
     const r1 = copyParam(p1, COLOURS, s16, 20);
     const r2 = copyParam(p2, COLOURS, s8, 20);
     // Mid-loop out-of-bounds palette index bailout
     s16[11] = 99;
     const p4 = new Uint32Array(20);
     p4.fill(0x12345678);
     const rBail = copyConst(p4, COLOURS, s16);
     // Offset copy + small count (<4) + fallback on plain array
     const rOff = copyOffset(p3, COLOURS, s8, 3, 12);
     const rSmall = copyParam(new Uint32Array(3), COLOURS, s8, 2);
     const plainDst = [0, 0, 0, 0, 0, 0];
     copyParam(plainDst, COLOURS, s8, 6);
     // Overlapping ArrayBuffer aliasing between dst, pal, and src
     const ab = new ArrayBuffer(128);
     const aliasedDst = new Uint32Array(ab, 0, 16);
     const aliasedPal = new Uint32Array(ab, 16, 16);
     const aliasedSrc = new Uint16Array(ab, 8, 16);
     for (let i = 0; i < 16; i++) aliasedPal[i] = (0xFF000000 | (i * 7 + 1)) >>> 0;
     for (let i = 0; i < 16; i++) aliasedSrc[i] = i & 7;
     copyParam(aliasedDst, aliasedPal, aliasedSrc, 16);
     // Soundness of T@, on Uint16Array/Uint8Array/Int32Array: OOB -> undefined, receiver switch -> string/double
     function readIdx(a, i) { const x = a[i]; return [x, x === undefined, typeof x, x + 1].join(":"); }
     const i32 = new Int32Array([-2147483648, 2147483647, -1, 0]);
     const rSound = [
       readIdx(i32, 0), readIdx(i32, 1), readIdx(i32, 4),
       readIdx(s16, 0), readIdx(s16, 20),
       readIdx(["hi"], 0), readIdx(new Float64Array([1.5]), 0)
     ].join("/");
     return [r1, r2, rBail, rOff, rSmall, plainDst.join(","), aliasedDst.join(","), rSound].join("|");
   })()`,
  // Polymorphic prototype lookups (JS-LOOKUP-FAST + PIC! VCOPY) and shape/table GC draining.
  `"use strict";(function(){
     const p0 = {};
     for (let i = 0; i < 16; i++) p0["k" + i] = i + 1;
     delete p0.k3;
     const p1 = Object.create(p0); p1.a = 100; p1.b = 200;
     const p2 = Object.create(p1); p2.c = 300;
     const objs = [];
     for (let i = 0; i < 8; i++) {
       const o = Object.create(p2);
       o["x" + i] = i * 10;
       objs.push(o);
     }
     let s = 0;
     for (let i = 0; i < 2000; i++) {
       const o = objs[i & 7];
       s += o.k0 + o.k15 + o.a + o.c + (o.k3 === undefined ? 1 : 0);
     }
     return s;
   })()`,
  // TypedArray.length fast path (GET-SLOT, + PAL-END,) and prototype/own-property invalidation.
  `"use strict";(function(){
     function getLen(x) { return x.length; }
     function copyLen(dst, pal, src) {
       for (let i = 0; i < src.length; i++) dst[i] = pal[src[i]];
       return dst[0] + dst[dst.length - 1];
     }
     const u8 = new Uint8Array(12), u16 = new Uint16Array(12), u32 = new Uint32Array(12), f64 = new Float64Array(5);
     const pal = new Uint32Array(16);
     for (let i = 0; i < 16; i++) pal[i] = (0xFF000000 | (i * 11 + 3)) >>> 0;
     for (let i = 0; i < 12; i++) { u8[i] = i & 15; u16[i] = (11 - i) & 15; }
     let sum = 0;
     for (let i = 0; i < 20; i++) sum += getLen(u8) + getLen(u16) + getLen(u32) + getLen(f64) + getLen([1, 2, 3]) + (getLen(42) === undefined ? 1 : 0);
     const r1 = copyLen(u32, pal, u16);
     u8[7] = 99;
     const d2 = new Uint32Array(12); d2.fill(7);
     const rBail = copyLen(d2, pal, u8);
     const custom = new Uint16Array(12);
     Object.defineProperty(custom, "length", { value: 4 });
     const d3 = new Uint32Array(12); d3.fill(9);
     copyLen(d3, pal, custom);
     const rOwn = getLen(custom) + ":" + d3[3] + ":" + d3[4];
     const TProto = Object.getPrototypeOf(Uint8Array.prototype);
     const origDesc = Object.getOwnPropertyDescriptor(TProto, "length");
     Object.defineProperty(TProto, "length", { get() { return 3; }, configurable: true });
     const d4 = new Uint32Array(12); d4.fill(5);
     copyLen(d4, pal, u16);
     const rProto = getLen(u16) + ":" + d4[2] + ":" + d4[3];
     Object.defineProperty(TProto, "length", origDesc);
     const rRestored = getLen(u16);
     return [sum, r1, rBail, d2[6], d2[7], d2[8], rOwn, rProto, rRestored].join("|");
   })()`,
  // Wave 6: VIEW-HINTS/SAMPLE-OBJ propagation across this.prop, chained props, arrays of views,
  // closure/global/local aliases, and receiver type-switch/OOB/error bailouts.
  `"use strict";(function(){
     globalThis.__w6u16 = new Uint16Array([10, 500, 65535, 3]);
     globalThis.__w6mod = { u8: new Uint8Array([1, 2, 255, 0x80]) };
     const closedU8 = new Uint8Array([5, 6, 7, 250]);
     class Machine {
       constructor() {
         this.u8 = new Uint8Array([0, 127, 128, 255]);
         this.i8 = new Int8Array([-128, -1, 0, 127]);
         this.u16 = new Uint16Array([0, 32768, 65535, 1]);
         this.i16 = new Int16Array([-32768, -1, 0, 32767]);
         this.i32 = new Int32Array([-2147483648, -1, 0, 2147483647]);
         this.u32 = new Uint32Array([0, 0x7fffffff, 0x80000000, 0xffffffff]);
         this.u8c = new Uint8ClampedArray([0, 10, 255, 42]);
         this.nested = { ram: new Uint8Array([11, 22, 33, 44]) };
         this.banks = [new Uint8Array([9, 8, 7, 6]), new Uint8Array([1, 2, 3, 4])];
       }
       readAll(i) {
         const r = this.u8;
         let late = null;
         late = this.nested.ram;
         return [
           r[i], this.i8[i], this.u16[i], this.i16[i], this.i32[i], this.u32[i],
           this.u8c[i], late[i], this.banks[i & 1][i], closedU8[i],
           __w6u16[i], __w6mod.u8[i], r[i] & 0x7f, this.i8[i] & 0xff, (this.u8[i] | 0)
         ].join(",");
       }
       writeAll(i, v) {
         const r = this.u8;
         r[i] = v; this.i8[i] = v; this.u16[i] = v; this.i16[i] = v;
         this.i32[i] = v; this.u32[i] = v; this.u8c[i] = v;
         closedU8[i] = v; __w6u16[i] = v; __w6mod.u8[i] = v;
       }
     }
     const m = new Machine();
     const out = [m.readAll(0), m.readAll(2), m.readAll(3), m.readAll(99)];
     m.writeAll(1, 300.9);
     m.writeAll(2, -5.2);
     out.push(m.readAll(1), m.readAll(2));
     // Receiver type-switch bailouts on compiled method
     function getMask(a, i) { return (a[i] & 7) + ":" + (a[i] + 1) + ":" + (a[i] | 0); }
     const u8 = new Uint8Array([9, 255]);
     out.push(getMask(u8, 0), getMask(u8, 1), getMask(u8, 99), getMask(u8, -1));
     out.push(getMask(new Int8Array([-1, -128]), 0));
     out.push(getMask(new Uint32Array([0x80000005]), 0));
     out.push(getMask(new Float64Array([15.75]), 0));
     out.push(getMask([13, "15", , { valueOf(){ return 14; } }], 1));
     out.push(getMask([13, "15", , { valueOf(){ return 14; } }], 2));
     out.push(getMask([13, "15", , { valueOf(){ return 14; } }], 3));
     out.push(getMask("abc", 0));
     let errs = [];
     try { getMask([1n], 0); } catch (e) { errs.push(e.name); }
     try { getMask(undefined, 0); } catch (e) { errs.push(e.name); }
     delete globalThis.__w6u16; delete globalThis.__w6mod;
     return out.join("|") + "#" + errs.join(",");
   })()`,
  // Wave 6: Dense integer switch jump table (duplicate cases, fallthrough, default positions,
  // -0/5.0/NaN/Infinity/string/BigInt/out-of-range inputs, and nested/looped switches).
  `"use strict";(function(){
     function sw(x) {
       let r = "";
       switch (x) {
         case 0: r += "z"; break;
         case 1:
         case 2: r += "12";
         case 3: r += "3"; break;
         default: r += "D"; break;
         case 2: r += "DUP"; break;
         case 5: r += "five"; break;
         case 0xa5: r += "lda"; break;
         case 0xfe: r += "fe"; break;
       }
       return r;
     }
     function swOffset(x) {
       switch (x) {
         case 10: return "a";
         case 11: return "b";
         case 12: return "c";
         case 13: return "d";
         case 15: return "f";
       }
       return "none";
     }
     const inputs = [0, -0, 1, 2, 3, 4, 2.5 + 2.5, 5.5, 0xa5, 0xfe, 0xff, -1, 1000, 2147483647, -2147483648, NaN, Infinity, -Infinity, "5", null, undefined, 5n, {}];
     const a = inputs.map(sw).join(",");
     const b = [9, 10, 11, 12, 13, 14, 15, 16, 5.5 + 5.5].map(swOffset).join(",");
     let acc = 0;
     for (let i = 0; i < 64; i++) {
       switch (i & 7) {
         case 0: acc += 1; break; case 1: acc += 2; break; case 2: acc += 4; break; case 3: acc += 8; break;
         case 4: acc += 16; break; case 5: acc += 32; break; case 6: acc += 64; break; case 7: acc += 128; break;
       }
     }
     return a + "|" + b + "|" + acc;
   })()`,
  // Wave 6: Branch-inverted inline/overflow/proto/2-way PIC properties, strict %O narrowing, and GC stress.
  `"use strict";(function(){
     const proto = { pval: 77, getTwice() { return this.k0 + this.k39 + this.pval; } };
     function mkObj(extra) {
       const o = Object.create(proto);
       if (extra) o.tag = { name: "odd" };
       for (let i = 0; i < 40; i++) o["k" + i] = i;
       o.box = { v: extra ? 10 : 20 };
       return o;
     }
     const a = mkObj(false), b = mkObj(true);
     function step(o, i) {
       o.k0 = (o.k0 + 1) & 0xff;
       o.k39 = (o.k39 + 2) & 0xff;
       const old = o.box;
       o.box = { v: old.v + (i & 3), prev: i & 1 ? null : old };
       return o.getTwice() + o.pval + o.box.v;
     }
     let s = 0;
     for (let i = 0; i < 400; i++) s += step(i & 1 ? b : a, i);
     // Shadow prototype property on b to exercise COLD-GET-PROTO
     b.pval = 123;
     s += step(a, 1) + step(b, 2);
     // Strict property set on primitive must still throw
     function setStrict(v) { this.k0 = v; return this.k0; }
     let threw = "";
     try { setStrict.call(5, 1); } catch (e) { threw = e.name; }
     return [s, a.k0, a.k39, b.k0, b.k39, a.box.v, b.box.v, threw].join("|");
   })()`,
  // Wave 6: Immediate bitwise ops, fused wrapping (a+b)&mask / (a-b)|0 (including overflow & non-int cold paths),
  // and branchless CSEL/CSET ternaries (including edge INT_MAX/INT_MIN and compound &&/|| conditions).
  `"use strict";(function(){
     function bitImm(x) {
       return [
         x & 0xff, 0xff & x, x & 0x7fffffff, x & 0x80000000, x & ~1, x & ~0x80, x & 0x55,
         x | 0x80, 0x40 | x, x | 0, x ^ 0x7fffffff, x ^ 0x55
       ].join(",");
     }
     function wrapOps(a, b) {
       return [(a + b) | 0, (a - b) | 0, (a + b) & 0xff, (a - b) & 0xffff, (a + 1) & 0xffff, (0x100 + b) & 0xffff].join(",");
     }
     function tern(v, a, b) {
       const t1 = v === 0 ? 1 : 0;
       const t2 = v === 0 ? 0 : 1;
       const t3 = v === 0 ? 2 : 0;
       const t4 = v > 5 ? 0x40 : 0x20;
       const t5 = (v === 1 ? 0x7fffffff : -2147483648) + (v === 1 ? 1 : -1);
       const t6 = (a && b) ? 10 : 20;
       const t7 = (a || b) ? 30 : 40;
       return [t1, t2, t3, t4, t5, t6, t7].join(",");
     }
     const res = [
       bitImm(0x12345678), bitImm(-1), bitImm(3.9),
       wrapOps(0x7fffffff, 1), wrapOps(-2147483648, 1), wrapOps(0x7fffffff, 2),
       wrapOps(1.5, 2.5), wrapOps("1", "2"), wrapOps({ valueOf(){ return 300; } }, 5),
       tern(0, 1, 1), tern(1, 1, 0), tern(6, 0, 0), tern(6, 0, 1)
     ];
     let bigErr = "";
     try { wrapOps(1n, 2n); } catch (e) { bigErr = e.name; }
     return res.join("|") + "#" + bigErr;
   })()`,
  // Wave 7: Closure-heavy JFREE@/JFREE! & JVAR@/JVAR! across nested scopes (levels 0..2),
  // switch/branches/calls/try-catch, for(let) fresh block envs, typed arrays, and GC write barriers.
  `"use strict";(function(){
     let g0 = 10, gObj = { v: 1 };
     const ram = new Uint8Array(256);
     for (let i = 0; i < 256; i++) ram[i] = (i * 13 + 7) & 0xff;
     function middle() {
       let m1 = 20, mObj = { tag: "m", n: 2 };
       let acc = 0, pc = 0, cycles = 0;
       function bump(k) { acc = (acc + k + g0) & 0xffff; return acc; }
       function inner() {
         let l2 = 30;
         let sum = 0;
         for (let i = 0; i < 60; i++) {
           const op = ram[pc & 255] & 7;
           pc = (pc + 1) & 255;
           switch (op) {
             case 0: acc = (acc + m1 + g0 + l2) & 0xffff; cycles += 2; break;
             case 1: acc = (acc ^ ram[pc]) & 0xff; cycles += 3; break;
             case 2: m1 = (m1 + 1) & 0xff; g0 = (g0 + 1) & 0xff; cycles += 2; break;
             case 3: acc = bump(i & 7); cycles += 4; break;
             case 4:
               mObj = { tag: "n" + i, n: mObj.n + 1, prev: i & 1 ? null : mObj };
               gObj = { v: gObj.v + 1, ref: mObj };
               cycles += 2;
               break;
             case 5:
               try {
                 if ((i & 3) === 0) throw i;
                 l2 = (l2 + 1) & 0xff;
               } catch (e) {
                 l2 = (l2 + e) & 0xff;
               }
               cycles += 3;
               break;
             default:
               ram[(i * 3) & 255] = acc & 0xff;
               cycles += 1;
               break;
           }
           sum = (sum + acc + m1 + g0 + l2 + mObj.n + gObj.v) | 0;
         }
         return [sum, acc, m1, g0, l2, cycles, mObj.n, gObj.v].join(",");
       }
       // Block-scoped for(let) envs with JVAR@/JVAR!
       const fns = [];
       for (let k = 0; k < 5; k++) {
         let box = { x: k };
         fns.push(() => { box = { x: box.x + k + 1 }; return box.x; });
       }
       const r1 = inner();
       const r2 = fns.map(f => f() + f()).join(",");
       return r1 + "|" + r2;
     }
     return middle();
   })()`,
  // Wave 7: H-TRUTH / RTRUE truthy fast paths on all JS types (0, -0, 1, NaN, Infinity, "", "a",
  // ropes, null, undefined, true, false, {}, [], fn, Symbol, 0n, 1n, -1n) across known & mixed paths.
  `"use strict";(function(){
     const emptyRope = ("" + "").slice(0);
     const nonEmptyRope = ("ab" + "cd") + ("ef" + "gh");
     const vals = [
       0, -0, 1, -1, 0.5, -0.5, NaN, Infinity, -Infinity,
       "", "a", emptyRope, nonEmptyRope,
       null, undefined, true, false,
       {}, [], function(){}, Symbol("s"),
       0n, 1n, -1n, 0x10000000000000000n
     ];
     function testAny(v) {
       let r = 0;
       if (v) r |= 1;
       if (!v) r |= 2;
       r |= (v ? 4 : 8);
       r |= ((v && 1) ? 16 : 0);
       r |= ((v || 0) ? 32 : 0);
       return r;
     }
     function testObj(o) {
       o.k = 1; // strict JSET narrows o to %O
       return (o ? 1 : 0) + (!o ? 2 : 0);
     }
     function testIntNilBool(c) {
       const x = c === 0 ? 0 : c === 1 ? 7 : c === 2 ? null : c === 3 ? undefined : c === 4 ? false : true;
       return (x ? 1 : 0) + (!x ? 2 : 0);
     }
     function testDbl(x) {
       const d = x + 0.0;
       return (d ? 1 : 0) + (!d ? 2 : 0);
     }
     const a = vals.map(testAny).join(",");
     const b = [testObj({}), testObj([]), testObj(function(){})].join(",");
     const c = [0, 1, 2, 3, 4, 5].map(testIntNilBool).join(",");
     const d = [0, -0, 1.5, -1.5, NaN, Infinity, -Infinity].map(testDbl).join(",");
     // Verify flattened rope truthiness
     const flatEmpty = ("" + "");
     flatEmpty.length;
     const flatNonEmpty = ("hello" + "world");
     flatNonEmpty.length;
     return a + "|" + b + "|" + c + "|" + d + "|" + testAny(flatEmpty) + "," + testAny(flatNonEmpty);
   })()`,
  // Wave 7: DRAIN-FAST 2-at-a-time & odd-tail value scanning, SWEEP-FAST pipelining, ARM-ALLOC & write barriers.
  `"use strict";(function(){
     const keep = [];
     // Build objects & arrays with 0, 1, 2, 3, 4, 5, 7, 17 slots (both pointer-heavy & mixed int/ptr/dbl)
     for (let round = 0; round < 40; round++) {
       const arr1 = [ { r: round } ];
       const arr2 = [ round, { r: round + 1 } ];
       const arr3 = [ { r: round }, round, { r: round + 2 } ];
       const arr5 = [ 1.5, null, { a: arr1 }, undefined, { b: arr2 } ];
       const arr17 = [];
       for (let j = 0; j < 17; j++) arr17.push(j % 3 === 0 ? { k: j, p: arr3 } : j % 3 === 1 ? j : "s" + round + "_" + j);
       const big = {};
       for (let j = 0; j < 20; j++) big["p" + j] = (j & 1) ? { v: j + round } : j;
       let capA = { x: round }, capB = arr5, capC = round;
       const cl = () => capA.x + capB[2].a[0].r + capC;
       // Overwrite pointers & ints in both objects and closure env to stress ARM-V! and RGREY
       capA = { x: round * 2 };
       capC = round + 3;
       big.p1 = round;
       big.p2 = { v: round + 99 };
       if ((round & 3) === 0) keep.push([arr1, arr2, arr3, arr5, arr17, big, cl]);
     }
     let total = 0;
     for (let i = 0; i < keep.length; i++) {
       const [a1, a2, a3, a5, a17, big, cl] = keep[i];
       total += a1[0].r + a2[1].r + a3[2].r + a5[4].b[0] + a17[15].k + big.p2.v + cl();
     }
     return total;
   })()`,
];
