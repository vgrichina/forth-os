// Programs by chance for test/js262.js fuzz=N: numbers at the edges of what an integer is, locals that change their kind in loops,
// elements, properties, variables that closures use. What node prints is right. program(rnd) -> text
module.exports = rnd => {
  const pick = a => a[rnd(a.length)], strings = rnd(4) === 0, V = ['a', 'b', 'c', 'p', 'q', 'r', 's', 't'], lets = () => pick(V); let depth = 0, loops = 0, ids = 0;
  const N = ['0', '1', '2', '3', '7', '(-1)', '(-0)', '31', '32', '33', '255', '256', '4095', '4096', '65535', '1e5', '2147483647', '(-2147483648)', '2147483648', '4294967295', '1073741824', '.5', '1.5', '(-2.25)', '1e-7', '1e300', 'NaN', 'Infinity', '46341'];
  const odd = () => pick(strings ? ['undefined', 'null', 'true', 'false', '"7"', '"x"', '""'] : ['undefined', 'null', 'true', 'false']);
  const expr = d => d <= 0 || rnd(5) === 0 ? pick([lets, lets, lets, () => pick(N), () => pick(N), () => rnd(6) ? lets() : odd()])() : pick([
    ...Array(6).fill(() => `(${expr(d - 1)}${pick(['+', '+', '-', '-', '*', '/', '%'])}${expr(d - 1)})`),
    ...Array(3).fill(() => `(${expr(d - 1)}${pick(['&', '|', '^', '<<', '>>', '>>>'])}${expr(d - 1)})`),
    () => `(${expr(d - 1)}${pick(['|0', '>>>0', '>>1', '<<3', '>>>28', '&255', '+1', '-1', '*2', '%8'])})`, () => `(${expr(d - 1)}${pick(['|0', '>>>0', '>>31', '<<31', '>>>1', '&-2'])})`,
    () => `(${cond(d - 1)}?${expr(d - 1)}:${expr(d - 1)})`, () => `(${expr(d - 1)}${pick(['&&', '||', '??'])}${expr(d - 1)})`, () => `(${cond(d - 1)})`,
    () => `(${pick(['-', '+', '~', '!'])}${expr(d - 1)})`, () => `A[${expr(d - 1)}]`, () => `A[${pick(['0', '1', '2', '3'])}]`, () => `F[(${expr(d - 1)})&7]`, () => `O.${pick(['x', 'y', 'z'])}`,
    () => `(${lets()}${pick(['++', '--'])})`, () => `(${pick(['++', '--'])}${lets()})`, () => `(${lets()}${pick(['=', '+=', '-=', '*=', '|=', '&='])}${expr(d - 1)})`,
    () => `f(${expr(d - 1)},${expr(d - 1)})`, () => `f(${expr(d - 1)})`, () => `O.m(${expr(d - 1)},${expr(d - 1)},${expr(d - 1)})`, () => `k(${expr(d - 1)})`, () => `Math.${pick(['abs', 'floor', 'sqrt', 'max', 'min', 'round', 'ceil', 'imul'])}(${expr(d - 1)},${expr(d - 1)})`])();
  const cond = d => rnd(4) ? `${expr(d)}${pick(['<', '>', '<=', '>=', '===', '!==', '==', '!='])}${expr(d)}` : d > 0 && rnd(2) ? `(${cond(d - 1)})${pick(['&&', '||'])}(${cond(d - 1)})` : expr(d);
  const small = strings ? V.map(v => `if(typeof ${v}==='string'&&${v}.length>40)${v}=${v}.length;`).join('') : '';
  const block = n => { let s = ''; while (n--) s += stat(); return s; };
  const stat = () => pick([...Array(5).fill(() => `${lets()}${pick(['=', '=', '=', '+=', '-=', '*=', '|=', '^=', '>>=', '>>>=', '%='])}${expr(3)};`), () => `${lets()}${pick(['++', '--'])};`,
    () => `if(${cond(2)}){${block(1 + rnd(3))}}`, () => `if(${cond(2)}){${block(1 + rnd(2))}}else{${block(1 + rnd(2))}}`,
    () => `A[${pick(['0', '1', '2', `(${expr(1)})&3`])}]${pick(['=', '+='])}${expr(2)};`, () => `F[(${expr(1)})&7]=${expr(2)};`, () => `O.${pick(['x', 'y', 'z'])}${pick(['=', '+=', '*='])}${expr(2)};`,
    () => `print(${expr(2)},${lets()});`, () => loops > 1 ? `${lets()}=${expr(2)};` : loop(), () => loops > 1 ? `${lets()}--;` : loop(),
    () => loops ? `if(${cond(1)})${pick(['break', 'continue'])};` : `${lets()}=${expr(2)};`])();
  const loop = () => { loops++; const i = 'i' + ids++, n = 1 + rnd(5), body = small + block(1 + rnd(4)); loops--;
    return pick([`for(let ${i}=0;${i}<${n};${i}++){${lets()}=${i};${body}}`, `for(let ${i}=${n};${i}-->0;){${body}${lets()}+=${i};}`, `for(let ${i}=0;${i}<=${n};${i}+=.5){${body}}`,
      `for(let ${i}=0,j=2147483645;${i}<${n};${i}++,j++){${body}${lets()}=j;}`, `{let ${i}=${n};while(${i}>0){${i}--;${body}}}`, `{let ${i}=0;do{${body}}while(++${i}<${n});}`]); };
  const start = () => pick([() => pick(N), () => pick(N), () => '0', () => 'a', () => odd()])();
  const body = `let p=${start()},q=${start()},r=${start()},s=${start()},t=${start()};const k=x=>{t=${rnd(2) ? 'x' : 't+1'};return s};${block(3 + rnd(6))}print(a,b,c,p);print(q,r,s,t);print(A.map(x=>typeof x==='number'?x:typeof x).join());print(O.x,O.y,O.z);return ${expr(2)}`;
  const arg = () => pick([() => pick(N), () => String(rnd(100)), () => odd()])();
  return `const F=new Array(8).fill(.25);const O={x:1,y:2.5,z:-7,m(u,v){this.x=u;return v}};const A=[1,2,3.5];function f(u,v){return u<v?u:v}\nfunction g(a,b,c){A.length=Math.min(A.length,9);${body}}\n` +
    `for(const x of [[${arg()},${arg()},${arg()}],[1,2,3],[${arg()},${arg()}],[${arg()},.5,${arg()}]])try{print(g(...x))}catch(e){print(e.name)}\ng(${arg()},${arg()},${arg()})`;
};
