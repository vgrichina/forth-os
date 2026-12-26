#!/usr/bin/env node
// web/canvas2d.fth beside headless Chrome: the same drawings, each pixel compared. Run ./build.sh first.
//   canvas2d.js [js|arm|x86 ..] [name ..]     without: all three machines, all drawings; times: how long things take on the ARM
// js is compared with Chrome, the others must give the same pixels as js to the last bit. Pictures are in build/canvas2d-test
const fs = require('fs'), { run, CPU } = require('./paint.js'), { chrome } = require('./layout.js');
process.chdir(__dirname + '/..');
const DIR = 'build/canvas2d-test'; fs.mkdirSync(DIR, { recursive: true });
const hex = n => (n < 0 ? '-' : '') + Math.abs(n).toString(16).toUpperCase();
const cell = new DataView(new ArrayBuffer(4)), f = x => (cell.setFloat32(0, x), cell.getUint32(0).toString(16).toUpperCase());

// --- the drawings: any code for a CanvasRenderingContext2D; size W x H if nothing else is said ---
const W = 160, H = 120, PI = Math.PI;
const DRAW = {
  rects(c) {
    c.fillStyle = '#fff'; c.fillRect(0, 0, 160, 120); c.fillStyle = '#c00'; c.fillRect(10, 10, 30, 20); c.fillStyle = 'rgba(0,0,255,0.5)'; c.fillRect(25, 15, 30, 40);
    c.fillStyle = '#080'; c.fillRect(60.5, 10.25, 20, 20.5); c.fillRect(90, 10, -5, -5); c.fillRect(100.25, 20.5, 0.5, 30); c.fillRect(110, 20.3, 30, 0.4); c.clearRect(12, 12, 6, 6); c.clearRect(70.5, 15, 5.5, 5);
    c.fillRect(-50, 100, 1000, 5); c.fillRect(150, -20, 5, 500); c.fillRect(20.2, 80.2, .6, .6); },
  moved(c) {
    c.fillStyle = '#06c'; c.translate(20, 10); c.fillRect(0, 0, 10, 10); c.save(); c.rotate(0.5); c.fillRect(20, 0, 40, 20); c.scale(2, 0.5); c.fillStyle = '#f80'; c.fillRect(40, 0, 20, 30); c.restore();
    c.fillRect(100, 5, 10, 10); c.save(); c.transform(1, .2, -.3, 1, 40, 50); c.fillRect(0, 0, 50, 30); c.setTransform(0, 1, -1, 0, 100, 60); c.fillRect(0, 0, 10, 40); c.restore(); c.scale(-1, 1); c.fillStyle = '#222'; c.fillRect(-15, 40, 10, 12.5); },
  paths(c) {
    c.fillStyle = '#333'; c.beginPath(); c.moveTo(10, 10); c.lineTo(60, 20); c.lineTo(30, 60); c.closePath(); c.fill();
    c.beginPath(); c.moveTo(80, 10); c.quadraticCurveTo(120, 10, 110, 50); c.bezierCurveTo(90, 70, 60, 40, 80, 10); c.fillStyle = '#e33'; c.fill();
    c.beginPath(); c.arc(40, 90, 20, 0, 7); c.fillStyle = '#393'; c.fill(); c.beginPath(); c.arc(90, 90, 20, 0.5, 2.5, true); c.lineTo(90, 90); c.fill(); c.beginPath(); c.ellipse(130, 80, 25, 12, .6, 0, 5); c.fill();
    c.beginPath(); c.arc(130, 30, 3.5, 0, 2 * Math.PI); c.arc(145, 30, 1, 0, 2 * Math.PI); c.fill(); },
  holes(c) {
    const star = (x, y) => { c.beginPath(); for (let i = 0; i < 5; i++) c.lineTo(x + 30 * Math.sin(i * 4 * Math.PI / 5), y - 30 * Math.cos(i * 4 * Math.PI / 5)); c.closePath(); };
    star(40, 40); c.fill(); star(110, 40); c.fill('evenodd'); c.fillStyle = 'rgba(200,0,0,.6)'; c.beginPath(); c.rect(20, 80, 60, 30); c.rect(30, 85, 20, 20); c.moveTo(60, 85); c.lineTo(60, 105); c.lineTo(75, 105); c.lineTo(75, 85); c.fill();
    c.beginPath(); c.rect(90, 80, 60, 30); c.rect(100, 85, 40, 20); c.fill('evenodd'); },
  round(c) {
    c.beginPath(); c.roundRect(5, 5, 60, 40, 10); c.fill(); c.fillStyle = '#07c'; c.beginPath(); c.roundRect(75, 5, 60, 40, [30, 5, 20, 0]); c.fill(); c.beginPath(); c.roundRect(5, 55, 40, 50, 100); c.fill();
    c.beginPath(); c.moveTo(60, 60); c.arcTo(120, 60, 120, 110, 25); c.arcTo(120, 110, 60, 110, 10); c.lineTo(60, 110); c.fill(); c.beginPath(); c.moveTo(130, 60); c.arcTo(155, 60, 130, 100, 6); c.lineTo(130, 100); c.fill(); },
  strokes(c) {
    c.lineWidth = 1; c.beginPath(); c.moveTo(5.5, 5); c.lineTo(5.5, 50); c.moveTo(10, 5); c.lineTo(10, 50); c.moveTo(15, 5); c.lineTo(50, 50); c.stroke(); c.lineWidth = .4; c.beginPath(); c.moveTo(20, 5); c.lineTo(55, 50); c.stroke();
    c.lineWidth = 8; const z = (x, y) => { c.beginPath(); c.moveTo(x, y); c.lineTo(x + 25, y + 5); c.lineTo(x + 5, y + 25); c.stroke(); };
    c.strokeStyle = '#a00'; z(70, 12); c.lineJoin = 'round'; c.lineCap = 'round'; z(110, 12); c.lineJoin = 'bevel'; c.lineCap = 'square'; z(10, 70); c.lineJoin = 'miter'; c.miterLimit = 1.5; z(50, 70); c.strokeStyle = 'rgba(0,0,200,.5)';
    c.miterLimit = 10; c.beginPath(); c.moveTo(95, 70); c.lineTo(125, 75); c.lineTo(100, 105); c.closePath(); c.stroke(); c.lineWidth = 3; c.strokeRect(135, 60, 20, 30); c.strokeRect(135.5, 100.5, 15, 10); },
  curves(c) {
    c.lineWidth = 5; c.beginPath(); c.arc(40, 40, 30, 0, 2 * Math.PI); c.stroke(); c.lineWidth = 1; c.beginPath(); c.arc(40, 40, 20, 0, 2 * Math.PI); c.stroke(); c.lineWidth = 12; c.lineCap = 'round'; c.strokeStyle = '#08a';
    c.beginPath(); c.moveTo(90, 20); c.bezierCurveTo(180, 20, 60, 100, 150, 100); c.stroke(); c.save(); c.translate(40, 95); c.scale(3, 1); c.lineWidth = 4; c.beginPath(); c.arc(0, 0, 10, 0, 5); c.stroke(); c.restore();
    c.lineWidth = 6; c.beginPath(); c.arc(75, 75, 3, 0, 4); c.stroke(); },
  dashes(c) {
    c.setLineDash([10, 5]); c.beginPath(); c.moveTo(5, 10); c.lineTo(150, 10); c.stroke(); c.lineWidth = 4; c.lineDashOffset = 7; c.setLineDash([12, 3, 2]); c.beginPath(); c.moveTo(5, 25); c.lineTo(100, 25); c.lineTo(150, 50); c.stroke();
    c.lineCap = 'round'; c.setLineDash([0, 8]); c.beginPath(); c.moveTo(10, 45); c.lineTo(90, 60); c.stroke(); c.lineCap = 'butt'; c.setLineDash([6, 4]); c.lineDashOffset = 0; c.lineWidth = 2; c.strokeRect(20, 75, 40, 30); c.beginPath(); c.arc(110, 85, 25, 0, 2 * Math.PI); c.stroke(); },
  clips(c) {
    c.save(); c.beginPath(); c.rect(10, 10, 40, 30); c.clip(); c.fillRect(0, 0, 30, 200); c.restore(); c.save(); c.beginPath(); c.arc(90, 40, 30, 0, 7); c.clip(); c.fillStyle = '#c33'; c.fillRect(50, 20, 100, 100); c.beginPath(); c.arc(110, 50, 25, 0, 7); c.clip(); c.fillStyle = '#3c3'; c.fillRect(0, 0, 200, 200);
    c.clearRect(95, 45, 10, 10); c.restore(); c.save(); c.beginPath(); c.rect(20.5, 60.5, 50, 40); c.rect(30, 70, 20, 20); c.clip('evenodd'); c.beginPath(); c.moveTo(0, 60); c.lineTo(80, 80); c.lineTo(0, 110); c.fill(); c.restore(); c.fillStyle = '#00f'; c.fillRect(150, 110, 10, 10); },
  far(c) {
    c.beginPath(); c.moveTo(-1e6, 20); c.lineTo(1e6, 30); c.lineTo(1e6, 40); c.lineTo(-1e6, 35); c.fill(); c.beginPath(); c.moveTo(50, 60); c.lineTo(3e7, 1e7); c.lineTo(-5000, 1e8); c.fillStyle = 'rgba(0,100,0,.5)'; c.fill();
    c.lineWidth = 3; c.beginPath(); c.moveTo(-1e5, -1e5); c.lineTo(1e5, 1e5); c.stroke(); c.beginPath(); c.arc(80, 20000, 19940, 0, 2 * Math.PI); c.stroke(); c.beginPath(); c.arc(80, 60, 300, 0, 7); c.fillStyle = 'rgba(100,0,0,.1)'; c.fill(); },
  vertical(c) {
    const g = c.createLinearGradient(0, 0, 0, 120);
    g.addColorStop(0, '#203868'); g.addColorStop(1, '#0a1020');
    c.fillStyle = g; c.fillRect(0, 0, 160, 120);
    c.globalAlpha = .5; c.fillRect(5, 20, 55, 45); },
  gradients(c) {
    let g = c.createLinearGradient(10, 0, 70, 20); g.addColorStop(0, 'red'); g.addColorStop(.5, 'rgba(0,255,0,.5)'); g.addColorStop(1, 'blue'); c.fillStyle = g; c.fillRect(5, 5, 70, 40);
    g = c.createRadialGradient(120, 25, 5, 115, 25, 25); g.addColorStop(0, '#fff'); g.addColorStop(.3, '#ff0'); g.addColorStop(1, 'hsl(200, 80%, 30%)'); c.fillStyle = g; c.beginPath(); c.arc(120, 25, 24, 0, 7); c.fill();
    g = c.createRadialGradient(20, 80, 0, 50, 80, 15); g.addColorStop(0, '#f0f'); g.addColorStop(1, '#0f0'); c.fillStyle = g; c.fillRect(0, 50, 80, 60);
    c.save(); c.translate(120, 85); c.rotate(.5); c.scale(1, .5); g = c.createLinearGradient(-30, 0, 30, 0); g.addColorStop(.2, '#000'); g.addColorStop(.2, '#0cc'); g.addColorStop(.8, '#c0c'); c.strokeStyle = g; c.lineWidth = 12; c.strokeRect(-25, -25, 50, 50); c.restore(); },
  pictures(c, make) {
    const p = make(16, 12, k => { k.fillStyle = '#c00'; k.fillRect(0, 0, 8, 6); k.fillStyle = 'rgba(0,0,255,.5)'; k.fillRect(8, 6, 8, 6); k.fillStyle = '#0a0'; k.fillRect(6, 4, 4, 4); });
    c.fillStyle = '#eee'; c.fillRect(0, 0, 160, 120); c.drawImage(p, 5, 5); c.drawImage(p, 30, 5, 32, 24); c.drawImage(p, 4, 2, 8, 8, 70, 5, 30, 30); c.imageSmoothingEnabled = false; c.drawImage(p, 110, 5, 40, 30); c.drawImage(p, 0, 0, 10, 10, 5.5, 40.25, 15, 15); c.imageSmoothingEnabled = true;
    c.save(); c.translate(60, 70); c.rotate(.6); c.globalAlpha = .6; c.drawImage(p, -20, -15, 40, 30); c.restore(); c.save(); c.scale(-1, 1); c.drawImage(p, -120, 50); c.restore(); c.drawImage(p, 150, 50); c.drawImage(p, -5, 100); c.drawImage(p, -8, -6, 24, 18, 100, 80, 48, 36); },
  nearestRows(c, make) {
    const p = make(3, 4, k => {
      k.fillStyle = '#a20'; k.fillRect(0, 0, 3, 1);
      k.fillStyle = 'rgba(0,180,0,.5)'; k.fillRect(1, 1, 2, 1);
      k.fillStyle = '#068'; k.fillRect(0, 3, 3, 1);
    });
    c.fillStyle = '#ffe'; c.fillRect(0, 0, 160, 120);
    c.imageSmoothingEnabled = false;
    c.drawImage(p, 0, 0, 21, 28);
    c.drawImage(p, -7, 30, 21, 28);
    c.drawImage(p, 21, 0.5, 21, 28);
    c.globalAlpha = .5; c.drawImage(p, 42, 0, 21, 28); c.globalAlpha = 1;
    c.beginPath(); c.arc(84, 20, 15, 0, Math.PI * 2); c.clip();
    c.drawImage(p, 70, 6, 21, 28);
  },
  patterns(c, make) {
    const p = make(10, 8, k => { k.fillStyle = '#a40'; k.fillRect(0, 0, 5, 4); k.fillStyle = '#04a'; k.fillRect(5, 4, 5, 4); });
    c.fillStyle = c.createPattern(p, 'repeat'); c.fillRect(3, 3, 60, 40); c.fillStyle = c.createPattern(p, 'repeat-x'); c.fillRect(70, 0, 60, 40); c.fillStyle = c.createPattern(p, 'no-repeat'); c.fillRect(0, 0, 160, 120);
    c.save(); c.translate(80, 80); c.rotate(.4); c.scale(2, 2); c.fillStyle = c.createPattern(p, 'repeat'); c.beginPath(); c.arc(0, 0, 15, 0, 7); c.fill(); c.restore(); },
  itself(c) { c.fillStyle = '#c33'; c.fillRect(10, 10, 40, 30); c.fillStyle = '#33c'; c.fillRect(20, 20, 40, 30); c.drawImage(c.canvas, 7, 5); c.drawImage(c.canvas, 10, 10, 50, 50, 60, 40, 80, 70); c.globalCompositeOperation = 'copy'; c.drawImage(c.canvas, -4, 0); },
  modes(c) {
    c.fillStyle = 'rgba(40,120,200,.7)'; for (let i = 0; i < 11; i++) c.fillRect((i % 6) * 26 + 2, (i / 6 | 0) * 40 + 2, 16, 24); c.fillStyle = 'rgba(220,100,30,.6)';
    ['source-over', 'source-atop', 'destination-over', 'destination-out', 'lighter', 'xor', 'multiply', 'screen', 'overlay', 'darken', 'lighten'].forEach((m, i) => { c.globalCompositeOperation = m; c.fillRect((i % 6) * 26 + 8, (i / 6 | 0) * 40 + 8, 16, 24.5); }); },
  modes2(c) {
    c.fillStyle = 'rgba(40,120,200,.7)'; for (let i = 0; i < 6; i++) c.fillRect((i % 6) * 26 + 2, (i / 6 | 0) * 40 + 2, 16, 24); c.fillStyle = 'rgba(220,100,30,.6)';
    ['color-dodge', 'color-burn', 'hard-light', 'soft-light', 'difference', 'exclusion'].forEach((m, i) => { c.globalCompositeOperation = m; c.fillRect((i % 6) * 26 + 8, (i / 6 | 0) * 40 + 8, 16, 24); }); },
  ...Object.fromEntries(['source-in', 'source-out', 'destination-in', 'destination-atop', 'copy'].map(m => ['wide_' + m.replace('-', '_'), new Function('c', `c.fillStyle = 'rgba(40,120,200,.7)'; c.fillRect(10, 10, 80, 60);
    c.save(); c.beginPath(); c.arc(80, 60, 50, 0, 7); c.clip(); c.fillStyle = 'rgba(220,100,30,.6)'; c.globalCompositeOperation = '${m}'; c.beginPath(); c.moveTo(40, 20); c.lineTo(140, 60); c.lineTo(50, 100); c.fill(); c.restore();`)])),
  shadows(c) {
    c.shadowColor = 'rgba(0,0,0,.7)'; c.shadowBlur = 8; c.shadowOffsetX = 5; c.shadowOffsetY = 6; c.fillStyle = '#e80'; c.fillRect(10, 10, 40, 30); c.shadowBlur = 0; c.beginPath(); c.arc(90, 30, 18, 0, 7); c.fill(); c.shadowBlur = 20; c.shadowColor = '#00f'; c.shadowOffsetX = 0; c.shadowOffsetY = 0; c.lineWidth = 3; c.strokeRect(20, 65, 40, 35); c.fillStyle = 'rgba(0,200,0,.5)'; c.fillRect(100, 70, 30, 30); },
  data(c) {
    c.fillStyle = 'rgba(200,100,50,.4)'; c.fillRect(5, 5, 40, 40); c.fillStyle = '#080'; c.fillRect(30, 20, 30, 40); const d = c.getImageData(0, 0, 70, 70); c.putImageData(d, 80, 10); c.putImageData(d, 60, 80, 10, 10, 40, 20); c.putImageData(d, -20, 100); c.putImageData(d, 120, -30, 60, 60, -50, -50); },
  text(c) {
    c.fontKerning = 'none'; c.font = '16px F'; c.fillText('Hamburg, 1234', 5, 20); c.font = '32px F'; c.fillStyle = '#c00'; c.fillText('Text', 5, 55); c.font = '20px F'; c.lineWidth = 2; c.strokeText('Lines', 90, 50); c.textAlign = 'center'; c.fillStyle = '#00c'; c.fillText('middle', 80, 75); c.textAlign = 'right'; c.textBaseline = 'top'; c.fillText('top', 155, 60); c.textBaseline = 'middle'; c.textAlign = 'left'; c.fillText('squeezed text', 5, 85, 60);
    c.save(); c.translate(100, 95); c.rotate(-.2); c.fillText('turned', 0, 0); c.restore(); c.save(); c.scale(2.5, 1); c.fillText('wide', 1, 108); c.restore(); },
};

// --- the same calls as words of canvas2d.fth ---
const JOINS = ['miter', 'round', 'bevel'], CAPS = ['butt', 'round', 'square'];
const REPEATS = { repeat: 6, 'repeat-x': 2, 'repeat-y': 4, 'no-repeat': 0 }, ALIGNS = { left: 0, start: 0, center: 1, right: 2, end: 2 }, BASES = ['alphabetic', 'top', 'hanging', 'middle', 'ideographic', 'bottom'];
let names = 0; const name = () => 'V' + ++names;
class Words {
  constructor(w = W, h = H) { this.o = []; this.canvas = { id: 'KAN', w, h }; this.shade = ['#000', 0, 0, 0]; }
  keep(...x) { const v = name(); this.put(...x, 'VARIABLE', v, v, '!'); return v; }
  make(w, h, f) { const id = this.keep(hex(w), hex(h), 'K-NEW DUP K-ON'), k = new Words(w, h); k.canvas.id = id; f(k); this.o.push(...k.o); this.put(this.canvas.id, '@ K-ON'); return k.canvas; }
  gradient(style) { return { style, addColorStop: (at, v) => this.put(f(at), `S" ${v}" K-CSS-COLOR DROP`, style, '@ K-STOP') }; }
  createLinearGradient(...a) { return this.gradient(this.keep(...a.map(f), 'K-LINEAR')); }
  createRadialGradient(...a) { return this.gradient(this.keep(...a.map(f), 'K-RADIAL')); }
  createPattern(p, how) { return { style: this.keep(p.id, '@ K-PIXELS', REPEATS[how], 'K-PATTERN') }; }
  drawImage(p, ...a) { if (a.length < 4) a.push(p.w, p.h); if (a.length < 8) a = [0, 0, p.w, p.h, ...a]; this.put(p.id, '@ K-PIXELS', ...a.map(f), 'K-DRAW'); }
  getImageData(x, y, w, h) { const v = this.keep(hex(w * h * 4), 'K-GRAB'); this.put(v, '@', ...[x, y, w, h].map(hex), 'K-GET'); return { v, w, h }; }
  putImageData(d, x, y, ...a) { if (!a.length) a = [0, 0, d.w, d.h]; this.put(d.v, '@', ...[d.w, d.h, x, y, ...a].map(hex), 'K-PUT'); }
  text(word, t, x, y, max = Infinity) { const v = name(); this.put('CREATE', v, ...[...t].map(c => hex(c.charCodeAt(0)) + ' C, 0 C,')); this.put(v, hex(t.length), ...[x, y, max].map(f), word); }
  fillText(...a) { this.text('K-TEXT', ...a); } strokeText(...a) { this.text('K-STROKE-TEXT', ...a); }
  set font(v) { this.put(`S" ${v}" K-FONT`); } set textAlign(v) { this.put(ALIGNS[v], 'K-ALIGN'); } set textBaseline(v) { this.put(BASES.indexOf(v), 'K-BASE-LINE'); }
  set globalCompositeOperation(v) { this.put(`S" ${v}" K-OP-NAMED`); } set imageSmoothingEnabled(v) { this.put(+v, 'K-SMOOTH'); }
  shadow(i, v) { this.shade[i] = v; const [c, ...a] = this.shade; this.put(`S" ${c}" K-CSS-COLOR DROP`, ...a.map(f), 'K-SHADOW'); }
  set shadowColor(v) { this.shadow(0, v); } set shadowBlur(v) { this.shadow(1, v); } set shadowOffsetX(v) { this.shadow(2, v); } set shadowOffsetY(v) { this.shadow(3, v); }
  put(...x) { this.o.push(x.join(' ')); }
  floats(w, a) { this.put(...a.map(f), w); }
  save() { this.put('K-SAVE'); } restore() { this.put('K-RESTORE'); } beginPath() { this.put('K-BEGIN'); } closePath() { this.put('K-SHUT'); }
  arc(x, y, r, a, b, back) { this.put(...[x, y, r, a, b].map(f), back ? 1 : 0, 'K-ARC'); }
  ellipse(x, y, r, s, t, a, b, back) { this.put(...[x, y, r, s, t, a, b].map(f), back ? 1 : 0, 'K-ELLIPSE'); }
  roundRect(x, y, w, h, r) { r = [r].flat(); const [a, b = a, c = a, d = b] = r; this.put('CREATE RADII', ...[a, a, b, b, c, c, d, d].map(v => f(v) + ' ,')); this.put(...[x, y, w, h].map(f), 'RADII K-ROUND-RECT'); }
  fill(how) { this.put(how === 'evenodd' ? 1 : 0, 'K-FILL'); } clip(how) { this.put(how === 'evenodd' ? 1 : 0, 'K-CLIP'); } stroke() { this.put('K-STROKE'); }
  setLineDash(a) { this.put('CREATE DASHES', ...a.map(v => f(v) + ' ,')); this.put('DASHES', hex(a.length), 'K-DASH'); }
  set lineWidth(v) { this.floats('K-WIDTH', [v]); } set miterLimit(v) { this.floats('K-MITER', [v]); } set lineDashOffset(v) { this.floats('K-DASH-FROM', [v]); } set globalAlpha(v) { this.floats('K-ALPHA', [v]); }
  set lineCap(v) { this.put(CAPS.indexOf(v), 'K-CAP'); } set lineJoin(v) { this.put(JOINS.indexOf(v), 'K-CORNER-AS'); }
  style(v, which) { if (v.style) this.put(v.style, '@', which, 'K-PAINT!'); else this.put(`S" ${v}"`, which, 'K-STYLE'); }
  set fillStyle(v) { this.style(v, 0); } set strokeStyle(v) { this.style(v, 1); }
}
for (const [name, word] of Object.entries({ moveTo: 'K-MOVE', lineTo: 'K-LINE', rect: 'K-RECT', quadraticCurveTo: 'K-QUAD', bezierCurveTo: 'K-CURVE', arcTo: 'K-ARCTO', fillRect: 'K-FILL-RECT', clearRect: 'K-CLEAR-RECT',
  strokeRect: 'K-STROKE-RECT', translate: 'K-SHIFT', rotate: 'K-TURN', scale: 'K-SCALE', transform: 'K-TRANSFORM', setTransform: 'K-SET-TRANSFORM' })) Words.prototype[name] = function (...a) { this.floats(word, a); };

// --- running it ---
const files = cpu => ['web/html.fth', 'web/letters.fth', 'web/css.fth', 'web/rules.fth', 'web/classes.fth', 'web/layout.fth', 'web/grid.fth', 'web/places.fth', 'web/paint.fth', ...cpu === 'arm' ? ['web/paint64.fth', 'web/canvas64.fth'] :
  [cpu === 'js' ? 'web/canvasjs.fth' : 'web/canvas86.fth', 'web/canvaspl.fth'], 'web/path2d.fth', 'web/canvas2d.fth'];
const DUMP = `VARIABLE LAST   VARIABLE MANY
: RUN ( -- ) MANY @ IF LAST @ U. MANY @ . CR THEN ;
: DUMP-IT ( -- ) ." RUNS" CR 0 MANY !  K-BITS K-W K-H * FOR DUP @ LAST @ = MANY @ 0= 0= AND IF 1 MANY +! ELSE RUN DUP @ LAST ! 1 MANY ! THEN 4 + NEXT DROP RUN ." END" CR ;
: HASH ( -- ) 811C9DC5 K-BITS K-W K-H * FOR DUP @ ROT XOR 1000193 * DUP 10 RSHIFT XOR SWAP 4 + NEXT DROP ." HASH " U. CR ;
`;
// Letters: a font of this computer, if it is there
const FONT = ['/System/Library/Fonts/Supplemental/Arial.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'].map(n => fs.existsSync(n) && fs.readFileSync(n)).find(x => x) || Buffer.alloc(4);
let bad = 0; const say = (name, ok, more = '') => { if (!ok) bad++; console.log((ok ? 'ok   ' : 'FAIL ') + name + (more ? '  ' + more : '')); };
const words = name => { if (+name) return hostile(+name) + '\nSOUND'; const w = new Words(); DRAW[name](w, w.make.bind(w)); return w.o.join('\n'); };
async function ours(cpu, names, dump) {
  if (+names[0] && names.length > 8) return { ...await ours(cpu, names.slice(0, 8), dump), ...await ours(cpu, names.slice(8), dump) };  // the image holds 512 KB
  const start = `HEX ${CPU[cpu].data.toString(16)} ${cpu === 'js' ? '' : 'PHYS '}${cpu === 'arm' ? 'QUICK-PAINT ' : ''}\nDUP 2000000 + 3000000 K-ROOM ${hex(FONT.length)} 0 FONT+ DROP\n${DUMP}${SOUND}VARIABLE KAN VARIABLE KSP SP@ KSP !\n`;
  const parts = [start, ...names.map(n => `${hex(W)} ${hex(H)} K-NEW DUP KAN ! K-ON ." NAME ${n}" CR\n${words(n)}\nHASH ${dump ? 'DUMP-IT' : ''} SP@ KSP @ - . ." DEPTH" CR KAN @ K-GONE\n`)], texts = [];
  for (const p of parts) if (texts.length && texts.at(-1).length + p.length < 60000) texts[texts.length - 1] += p; else texts.push(texts.length ? 'HEX\n' + p : p);  // a file is at most 64 KB
  const top = `${DIR}/top.fth`, more = texts.map((t, i) => { const n = `${DIR}/${cpu}-${i}.fth`; fs.writeFileSync(n, t); return n; }); fs.writeFileSync(top, 'HEX 2D00000 DP !\n');
  const out = await run(cpu, 'canvas2d', [top, ...files(cpu), ...more], 'BYE', FONT, 300000), got = {};
  for (const m of out.matchAll(/NAME (\w+)\n([^]*?)HASH (.*)\n(?:RUNS\n([^]*?)END\n)?(.*) DEPTH/g)) { const g = got[m[1]] = { said: m[2].trim(), hash: m[3], depth: m[5].trim() };
    if (m[4]) { const b = Buffer.alloc(W * H * 4); let p = 0; for (const l of m[4].trim().split('\n')) { const [v, n] = l.trim().split(' ').map(x => parseInt(x, 16)); for (let i = 0; i < n; i++, p += 4) b.writeUInt32LE(v, p); } g.pixels = b; } }
  if (names.some(n => !got[n])) console.log(cpu + ' stopped: ' + out.slice(-600));
  return got;
}
const PAGE = names => `(async () => { const out = {}; const face = new FontFace('F', 'url(data:font/ttf;base64,${FONT.toString('base64')})'); try { document.fonts.add(await face.load()); } catch (e) {}
  const make = (w, h, f) => { const e = document.createElement('canvas'); e.width = w; e.height = h; f(e.getContext('2d')); return e; }; ${names.map(n => `{ const e = document.createElement('canvas'); e.width = ${W}; e.height = ${H}; const c = e.getContext('2d', { willReadFrequently: true });
  (${/^(function|\()/.test(DRAW[n]) ? DRAW[n] : 'function ' + DRAW[n]})(c, make); const d = c.getImageData(0, 0, ${W}, ${H}).data; let s = ''; for (const x of d) s += String.fromCharCode(x); out.${n} = btoa(s); }`).join('\n')} return out; })()`;
const theirs = async names => { const page = PAGE(names), kept = `${DIR}/chrome-${require('crypto').createHash('md5').update(page).digest('hex')}.json`; let r;  // what Chrome drew is kept in build/
  if (fs.existsSync(kept)) r = JSON.parse(fs.readFileSync(kept)); else { await chrome(async send => { const a = await send('Runtime.evaluate', { expression: page, awaitPromise: true, returnByValue: true }); if (a.exceptionDetails) throw Error(JSON.stringify(a.exceptionDetails).slice(0, 900)); r = a.result.value; }); fs.writeFileSync(kept, JSON.stringify(r)); }
  for (const n in r) { const b = Buffer.from(r[n], 'base64'); for (let i = 0; i < b.length; i += 4) for (let k = 0; k < 3; k++) b[i + k] = Math.round(b[i + k] * b[i + 3] / 255); r[n] = b; } return r; };
// over white, side by side: ours, theirs, where they differ
function picture(name, a, b) {
  const o = Buffer.alloc(W * 3 * H * 3); for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) for (let k = 0; k < 3; k++) { const i = (y * W + x) * 4, p = a[i + k] + 255 - a[i + 3], q = b[i + k] + 255 - b[i + 3];
    [p, q, 255 - Math.min(255, 4 * Math.max(...[0, 1, 2, 3].map(j => Math.abs(a[i + j] - b[i + j]))))].forEach((v, n) => o[(y * W * 3 + n * W + x) * 3 + k] = Math.max(0, Math.min(255, v))); }
  fs.writeFileSync(`${DIR}/${name}.ppm`, Buffer.concat([Buffer.from(`P6 ${W * 3} ${H} 255\n`), o]));
}
// How many pixels may differ by more than 8, and how many may be like none of Chrome's around it, where it is Skia that is
// farther from the exact area (counted with 16 x 16 points a pixel): curves of few pieces, thin slanted lines, coordinates beyond 32000, pictures at 16 places a pixel
const LOOSE = { paths: [350, 0], round: [300, 0], strokes: [600, 0], curves: [1000, 10], dashes: [400, 0], far: [600, 0], patterns: [600, 0], itself: [250, 0],
  text: [3500, 60] };   // Chrome on a Mac makes letters bolder and puts them between pixels; ours stand on whole ones
// --- values from nowhere: nothing may fault, hang or write into memory that is not its own ---
const NASTY = [0, -0, 1, -1, 1e-40, 1e9, -1e9, 1e38, Infinity, -Infinity, NaN, .5, 77.7, 160, 8000, 32768, -32768, 1e6, -1e6, 3e7, 5, 20, 33, 100, 60, 90, 2, 3, 1.5];
function hostile(seed) {
  let x = seed; const rnd = n => (x = (x * 1103515245 + 12345) & 0x7FFFFFFF, (x >>> 8) % n), v = () => rnd(3) ? NASTY[rnd(NASTY.length)] : rnd(200) - 20, vs = n => Array.from({ length: n }, v), big = () => [0, -5, 7, 100, 0x7FFFFFFF, -0x80000000, 0x40000000, -300][rnd(8)];
  const w = new Words(), p = w.make(16, 12, k => { k.fillStyle = '#c00'; k.fillRect(0, 0, 8, 6); }), d = w.getImageData(0, 0, 20, 20), MODES = 'source-over source-in destination-out lighter copy xor multiply overlay color-dodge color-burn soft-light difference'.split(' ');
  const calls = [() => w.moveTo(...vs(2)), () => w.lineTo(...vs(2)), () => w.lineTo(...vs(2)), () => w.quadraticCurveTo(...vs(4)), () => w.bezierCurveTo(...vs(6)), () => w.arc(...vs(5), rnd(2)), () => w.ellipse(...vs(7), rnd(2)), () => w.arcTo(...vs(5)), () => w.rect(...vs(4)),
    () => w.roundRect(...vs(4), vs(4)), () => w.closePath(), () => w.beginPath(), () => w.fill(rnd(2) && 'evenodd'), () => w.stroke(), () => w.fillRect(...vs(4)), () => w.clearRect(...vs(4)), () => w.strokeRect(...vs(4)), () => w.save(), () => w.restore(), () => rnd(3) || w.clip(),
    () => w.translate(...vs(2)), () => w.rotate(v()), () => w.scale(...vs(2)), () => w.transform(...vs(6)), () => w.setTransform(1, 0, 0, 1, 0, 0), () => w.setTransform(1, 0, 0, 1, 0, 0), () => w.lineWidth = v(), () => w.miterLimit = v(), () => w.lineCap = CAPS[rnd(3)], () => w.lineJoin = JOINS[rnd(3)], () => w.setLineDash(vs(rnd(5))), () => w.lineDashOffset = v(),
    () => w.globalAlpha = v(), () => w.globalCompositeOperation = MODES[rnd(MODES.length)], () => w.globalCompositeOperation = 'source-over', () => w.fillStyle = ['#12345678', 'rgb(1,2', '#', 'red', 'hsl(-1e9, 1e9%, 5%)', 'rgba(1e30,-5,.,2)'][rnd(6)], () => w.drawImage(p, ...vs(8)), () => w.drawImage(p, ...vs(4)), () => w.drawImage(w.canvas, ...vs(8)),
    () => { const g = rnd(2) ? w.createLinearGradient(...vs(4)) : w.createRadialGradient(...vs(6)); for (let i = rnd(4); i >= 0; i--) g.addColorStop([0, 1, .5, v()][rnd(4)], 'rgba(9,99,200,.5)'); w[rnd(2) ? 'fillStyle' : 'strokeStyle'] = g; }, () => w.fillStyle = w.createPattern(p, ['repeat', 'repeat-x', 'no-repeat'][rnd(3)]),
    () => w.putImageData(d, big(), big(), big(), big(), big(), big()), () => w.getImageData(big(), big(), 9, 7), () => { w.shade = [['#000', 'rgba(1,1,1,0)'][rnd(2)], v(), v(), v()]; w.shadowBlur = v(); }, () => w.font = ['1e9px x', 'bold 20px F', 'italic 700px F', '0px F', '12px mono', 'nothing'][rnd(6)], () => w.fillText('Ab g', ...vs(3)), () => w.strokeText('Q&', ...vs(2)),
    () => { w.put(...vs(2).map(f), 0, 'K-IN-PATH? DROP', ...vs(2).map(f), 'K-IN-STROKE? DROP'); }];
  for (let i = 0; i < 150; i++) calls[rnd(calls.length)](); return w.o.join('\n');
}
const SOUND = `: SOUND ( -- ) K-LOW @ BEGIN DUP K-END @ U< WHILE DUP DUP 4 + @ 2 U< 0= SWAP @ F AND OR IF . ." broken" CR EXIT THEN DUP @ DUP 10 U< IF 2DROP ." broken" CR EXIT THEN + REPEAT K-END @ = IF ." sound" ELSE ." broken" THEN CR ;\n`;
// where a machine draws other than js
async function how(cpu, off) {
  if (!off.length) return; const a = await ours(cpu, off, true), b = await ours('js', off, true);
  for (const n of off) { const p = a[n]?.pixels, q = b[n]?.pixels, d = []; if (p && q) p.forEach((v, i) => { if (v !== q[i]) d.push([Math.abs(v - q[i]), i, v, q[i]]); }); d.sort((x, y) => y[0] - x[0]); console.log(`     ${n}: ${d.length} bytes, ` + d.slice(0, 3).map(([, i, v, w]) => `${v} for ${w} at ${(i >> 2) % W},${(i >> 2) / W | 0} part ${i & 3}`).join('; ')); }
}
async function main(cpus, names, seeds) {
  const want = names.length ? await theirs(names) : {}, js = names.length ? await ours('js', names, true) : {};
  for (const n of names) { const a = js[n]?.pixels, b = want[n]; if (!a) { say('js ' + n, false, 'nothing'); continue; }
    picture(n, a, b); let some = 0, much = 0, worst = 0, at = 0; const near = i => { const x = i / 4 % W, y = i / 4 / W | 0; return [0, 1, 2, 3].some(k => { let lo = 255, hi = 0; for (let v = Math.max(0, y - 1); v <= Math.min(H - 1, y + 1); v++) for (let u = Math.max(0, x - 1); u <= Math.min(W - 1, x + 1); u++) { const p = b[(v * W + u) * 4 + k]; lo = Math.min(lo, p); hi = Math.max(hi, p); } return a[i + k] < lo - 16 || a[i + k] > hi + 16; }); }; for (let i = 0; i < a.length; i += 4) { const d = Math.max(...[0, 1, 2, 3].map(j => Math.abs(a[i + j] - b[i + j]))); if (d > 8) some++; if (d > 40 && near(i)) much++; if (d > worst) { worst = d; at = i / 4; } }
    const [s, m] = LOOSE[n] || [200, 0]; say('js ' + n, some <= s && much <= m && js[n].depth === '0', `${some} pixels > 8, ${much} wrong, worst ${worst} at ${at % W},${at / W | 0}` + (js[n].depth === '0' ? '' : ', stack ' + js[n].depth)); }
  if (names.length > 9) seeds = Array.from({ length: +process.env.HOSTILE || 40 }, (_, i) => `${i + 1}`); let first;
  if (seeds.length) { first = await ours('js', seeds, false); const off = seeds.filter(n => first[n]?.said !== 'sound' || first[n].depth !== '0'); say(`js ${seeds.length} times 150 calls with any numbers`, !off.length, off.map(n => n + ' ' + first[n]?.said + ' ' + first[n]?.depth).slice(0, 5).join('; ')); }
  for (const cpu of cpus) if (cpu !== 'js') {
    if (seeds.length) { const got = await ours(cpu, seeds, false), off = seeds.filter(n => got[n]?.said !== 'sound' || got[n].hash !== first[n]?.hash); say(`${cpu} the same with any numbers`, !off.length, off.join(' ')); await how(cpu, off); } if (!names.length) continue; const got = await ours(cpu, names, false), off = names.filter(n => got[n]?.hash !== js[n]?.hash); say(`${cpu} the same as js in ${names.length - off.length} of ${names.length}`, !off.length, off.join(' '));
    await how(cpu, off); }
}
// --- how long typical pictures take on the emulated ARM, 1080 x 1200; the phone is about 10 times slower than an M-chip ---
async function times() {
  let x = 7; const rnd = (a, b) => (x = (x * 1103515245 + 12345) & 0x7FFFFFFF, a + (x >>> 8) % (b - a)), table = (n, f) => `CREATE ${n} ` + Array.from({ length: 1000 }, f).flat().map(v => (Number.isInteger(v) && v > 9999 ? hex(v) : f32(v)) + ' ,').join('\n'), f32 = f;
  const JOBS = { 'clear all': '0 0 WH K-CLEAR-RECT', 'fill all': '0 0 WH K-FILL-RECT', 'fill all, half clear': '80FF8000 0 K-COLOR 0 0 WH K-FILL-RECT', '1000 rectangles 20 x 20': '3E8 EACH RECTS 4@ K-FILL-RECT NEXT', '1000 colored ones': '3E8 EACH R@ FF030201 * FF000000 OR 0 K-COLOR RECTS 4@ K-FILL-RECT NEXT', '1000 not on whole pixels': '3E8 EACH RECTF 4@ K-FILL-RECT NEXT',
    '500 circles, radius 10': '1F4 EACH K-BEGIN CIRCLES 4@ DROP 0 40C90FDB 0 K-ARC 0 K-FILL NEXT', '500 circles, radius 3': '1F4 EACH K-BEGIN CIRCLES 4@ 2DROP 40400000 0 40C90FDB 0 K-ARC 0 K-FILL NEXT', '500 lines, 1 wide': '1F4 EACH K-BEGIN RECTF 4@ 2DROP K-MOVE RECTF 10 + 4@ 2DROP K-LINE K-STROKE NEXT', 'a line through 500 points': 'K-BEGIN 1F4 EACH RECTF 4@ 2DROP K-LINE NEXT K-STROKE',
    '200 pictures 32 x 32': 'C8 EACH PIC @ K-PIXELS 0 0 42000000 DUP RECTS 4@ 2DROP 42000000 DUP K-DRAW NEXT', '200 of them twice as large': 'C8 EACH PIC @ K-PIXELS 0 0 42000000 DUP RECTS 4@ 2DROP 42800000 DUP K-DRAW NEXT', '200 of them turned': 'C8 EACH K-SAVE RECTS 4@ 2DROP K-SHIFT R@ N>~ K-TURN PIC @ K-PIXELS 0 0 42000000 DUP 0 0 42000000 DUP K-DRAW K-RESTORE NEXT',
    '40 letters': 'LETTERS 28 41200000 42C80000 7F800000 K-TEXT', 'gradient over all': 'LIN @ 0 K-PAINT! 0 0 WH K-FILL-RECT', 'round gradient over all': 'RAD @ 0 K-PAINT! 0 0 WH K-FILL-RECT', 'a picture over all, larger': 'PIC @ K-PIXELS 0 0 42000000 DUP 0 0 WH K-DRAW', '20 shadows': 'FF000000 41200000 40800000 40800000 K-SHADOW 14 EACH RECTS 4@ 2DROP 42C80000 DUP K-FILL-RECT NEXT' };
  const text = `QUICK-PAINT
${CPU.arm.data.toString(16)} PHYS DUP 2000000 + 3000000 K-ROOM ${hex(FONT.length)} 0 FONT+ DROP
//CUT
${table('RECTS', () => [rnd(0, 1060), rnd(0, 1180), 20, 20])}
//CUT
${table('RECTF', () => [rnd(0, 1060) + .3, rnd(0, 1180) + .7, 19.5, 20.2])}
//CUT
${table('CIRCLES', () => [rnd(0, 1060) + .3, rnd(0, 1180) + .7, 10, 0])}
//CUT
CREATE LETTERS ${[...'The quick brown fox jumps over a lazy dog'].map(c => hex(c.charCodeAt(0)) + ' C, 0 C,').join(' ')}
VARIABLE PIC  VARIABLE LIN  VARIABLE RAD  VARIABLE BEST
20 20 K-NEW DUP PIC ! K-ON  S" #c00" 0 K-STYLE 0 0 41800000 41800000 K-FILL-RECT S" rgba(0,99,0,.5)" 0 K-STYLE 41800000 41800000 DUP DUP K-FILL-RECT
438 4B0 K-NEW K-ON
0 0 44870000 44960000 K-LINEAR LIN !  0 FF0000FF LIN @ K-STOP 3F800000 80FF0000 LIN @ K-STOP
44000000 44000000 0 44000000 44000000 44800000 K-RADIAL RAD !  0 FF0000FF RAD @ K-STOP 3F800000 FFFF0000 RAD @ K-STOP
: WH 44870000 44960000 ;
VARIABLE I#
: 4@ ( a -- ) I# @ 10 * + DUP K-PT@ ROT 8 + K-PT@ ;
${Object.values(JOBS).map((t, i) => `: J${i} ${t.replace(/(\w+) EACH/g, '0 I# ! $1 FOR').replace(/NEXT/g, '1 I# +! NEXT')} ;`).join('\n')}
: BEST-OF ( xt -- ) 7FFFFFFF BEST ! 8 FOR K-RESET S" 16px F" K-FONT S" #246" 0 K-STYLE S" #246" 1 K-STYLE TICKS OVER EXECUTE TICKS SWAP - BEST @ MIN BEST ! NEXT DROP BEST @ F4240 HZ SCALE ." TIME " . CR ;
${Object.keys(JOBS).map((_, i) => `' J${i} BEST-OF`).join('\n')}
BYE`;
  fs.writeFileSync(`${DIR}/top.fth`, 'HEX 2D00000 DP !\n'); const parts = text.split('//CUT\n').map((t, i) => { const n = `${DIR}/times-${i}.fth`; fs.writeFileSync(n, 'HEX\n' + t); return n; });  // a file is at most 64 KB
  const out = await run('arm', 'canvas2d-times', [`${DIR}/top.fth`, ...files('arm'), ...parts], '', FONT, 120000), t = [...out.matchAll(/TIME (\w+)/g)].map(m => parseInt(m[1], 16));
  Object.keys(JOBS).forEach((n, i) => console.log(String(t[i] ?? '?').padStart(8) + ' us  ' + n)); if (t.length < Object.keys(JOBS).length) console.log(out.slice(-500));
}
if (require.main === module) { const a = process.argv.slice(2), cpus = a.filter(x => CPU[x]), names = a.filter(x => DRAW[x]), seeds = a.filter(x => +x);
  if (a.includes('times')) times().then(() => process.exit(0)); else main(cpus.length ? cpus : ['js', 'arm', 'x86'], names.length || seeds.length ? names : Object.keys(DRAW), seeds).then(() => { console.log(bad ? bad + ' failed' : 'all passed'); process.exit(bad ? 1 : 0); }); }
