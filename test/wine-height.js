#!/usr/bin/env node
// ARM layout regression for nested column growth, row stretch and absolute descendants.
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const snapshot = process.env.WINE_HOME;
const name = 'flex-height';
const success = 'flex height propagated';
const fixture = `<!doctype html><style>
body { margin:0; height:100dvh; display:flex; flex-direction:column; overflow:hidden }
#shell { display:flex; flex-direction:column; flex:1; min-height:0 }
#content { display:flex; flex:1; min-height:0 }
#screen-wrap { display:flex; flex:1; overflow:hidden; position:relative }
#screen-canvas-stack { flex:1 1 auto; min-height:0; position:relative }
#screen { position:absolute; top:0; left:0; width:100%; height:100% }
footer { height:30px }
</style><div id="shell"><div id="content"><div id="screen-wrap"><div id="screen-canvas-stack">
<canvas id="screen"></canvas></div></div></div></div><footer></footer>`;
const probe = `<script>
window.addEventListener('load', () => {
  const ids = ['shell', 'content', 'screen-wrap', 'screen-canvas-stack', 'screen'];
  const heights = ids.map(id => document.getElementById(id).clientHeight);
  console.log('heights ' + heights.join(',') + ' viewport ' + innerHeight);
  if (${!!snapshot}) console.log('styles ' + document.body.className + ' ' + ['shell','titlebar','toolbar','content','log','screen-wrap'].map(id => {
    const n = document.getElementById(id), style = getComputedStyle(n);
    return id + ':' + n.clientHeight + ':' + style.display + ':' + style.flexDirection;
  }).join(' '));
  if (heights.every(h => h > innerHeight / 2) && heights[2] === heights[3] && heights[3] === heights[4]
      && (${!!snapshot} || heights.every(h => h === innerHeight - 30))) console.log('${success}');
});
</script>`;
if (require.main === module) {
  const child = spawnSync(process.execPath, [path.join(__dirname, 'dom.js'), 'arm', name], {
    stdio: 'inherit',
    env: { ...process.env, PAGES: __filename, TIME: process.env.TIME || '45' },
  });
  if (child.error) throw child.error;
  process.exitCode = child.status ?? 1;
} else {
  // The offline capture lacks the runtime bundle that switches to the normal desktop mode.
  const html = snapshot ? fs.readFileSync(snapshot, 'utf8')
    .replace(/^<body>$/im, '<body class="no-debug">')
    .replace(/<\/body>/i, probe + '</body>') : fixture + probe;
  module.exports = [{ name, html, waitLoad: true, ends: [success] }];
}
