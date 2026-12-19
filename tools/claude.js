#!/usr/bin/env node
// Host end of disk/sys/claude.fth: claude.js socket
// Takes a question from the guest, runs Claude Code and streams the answer
// back. Claude's only tool is the one below, which runs Forth in the box, so
// it cannot touch this machine. It is served over local HTTP as MCP.
const { spawn } = require('child_process');
const { randomUUID } = require('crypto');
const fs = require('fs');
const http = require('http');
const net = require('net');
const path = require('path');
const command = process.env.FORTH_CLAUDE || 'claude';
const root = path.join(__dirname, '..');
const read = f => `\n=== ${f}\n` + fs.readFileSync(path.join(root, f), 'utf8');

const system = `You are Claude, living inside forth-os, a toy Forth OS. The person
types to you at its REPL and sees an 80x25 text screen.

Act, do not show source: when asked for anything that can be done or displayed,
do it with the forth tool, which runs code in their live REPL. Its output
appears on their screen and is returned to you, with any error and line number.
Fix errors yourself. The word .SCREEN returns the text on their screen to you
alone: use it to check drawings, or when they refer to something they see. Only print source if they ask to read it.
Words you define stay defined until power off; files on the disk stay for good.
You can use every word they can, and it is your call whether something deserves
a file: a quick answer or experiment does not, something they may want again
does. WRITE name.fth takes everything after the name, over many lines, as the
file; INCLUDE name.fth in a later call runs it. A file must hold the complete
program. Do not replace files of theirs unasked. Mention any file you write.
SAVE stores the whole live system, which then resumes at every boot; only run
it when asked. RM name.fth deletes a file. Do not change files you were not asked about.

Code starts in DECIMAL and may only use words from the sources below. This
Forth has FOR ... NEXT and no DO ... LOOP; IF and loops only work inside
definitions. Build programs in pieces and test the parts first. Every
loop must end, or poll INKEY and leave on Esc (27). The person can stop any
program with Ctrl-C; if ^C ends your output they did, so do not just rerun it.
Keep your own tests to a few seconds each: their screen is busy meanwhile. To let them play something interactive, run its main word last; the
tool returns when it ends. After drawing, put the cursor on a free line with AT.

Your words also go on that screen: be brief, plain ASCII, no markdown.
${['DESIGN.md', 'forth/core.fth', 'forth/boot.fth', 'forth/console.fth'].map(read).join('')}`;

const ascii = { '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-', '…': '...', '•': '*', '→': '->', '\t': '  ' };
const clean = s => s.replace(/[^\n\x20-\x7e]/gu, c => ascii[c] ?? '?');
const sleep = ms => new Promise(r => setTimeout(r, ms));

let socket;
const send = s => socket.write(s, 'latin1');

// --- the tool: one request to the guest at a time ---
let waiting;                    // { text, done, promise } until byte 4 arrives
async function request(bytes) {
  const patience = () => Promise.race([waiting.promise, sleep(45000)]);
  const busy = 'Still running, probably waiting for the person. End your turn, or try later.';
  if (waiting) { await patience(); if (waiting) return busy; }
  steady();
  const mine = waiting = { text: '' };
  mine.promise = new Promise(r => { mine.done = r; });
  send(bytes);
  await patience();
  return waiting === mine ? busy : mine.text.replace(/ +$/gm, '');
}
const tools = {
  forth: {
    description: 'Run Forth code in the live REPL. Returns what it printed.',
    inputSchema: { type: 'object', properties: { code: { type: 'string' } }, required: ['code'] },
    run: async ({ code }) => await request(`\x0e${clean(String(code))}\n\x0f`) || '(ran, printed nothing)',
  },
};
async function rpc({ method, params }) {
  if (method === 'initialize') return { protocolVersion: params.protocolVersion,
    capabilities: { tools: {} }, serverInfo: { name: 'box', version: '1' } };
  if (method === 'tools/list') return { tools: Object.entries(tools)
    .map(([name, { description, inputSchema }]) => ({ name, description, inputSchema })) };
  if (method === 'tools/call' && Object.hasOwn(tools, params.name))
    return { content: [{ type: 'text', text: await tools[params.name].run(params.arguments || {}) }] };
  if (method === 'ping') return {};
  throw Error('unknown method ' + method);
}
const secret = '/' + randomUUID();   // keeps other local programs out
const server = http.createServer(async (req, res) => {
  if (req.url !== secret || req.method !== 'POST') return res.writeHead(req.url === secret ? 405 : 404).end();
  let body = '';
  for await (const d of req) body += d;
  let call;
  try { call = JSON.parse(body); } catch { return res.writeHead(400).end(); }
  if (call.id === undefined) return res.writeHead(202).end();
  const reply = await rpc(call).then(result => ({ result }), e => ({ error: { code: -32601, message: e.message } }));
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ jsonrpc: '2.0', id: call.id, ...reply }));
});

// --- signs of life: a seconds counter, or a blinking corner once the
// screen may hold a drawing ---
let timer, seconds, drawn, blinks = 0;
function busy() {
  clearInterval(timer);
  seconds = 0;
  const tick = () => {
    if (waiting) return;
    if (drawn) { blinks ^= 1; send('\x06'); } else send(`\rThinking ${seconds++}s`);
  };
  tick();
  timer = setInterval(tick, drawn ? 500 : 1000);
}
function steady() {             // leave the screen as it was
  if (!timer) return;
  clearInterval(timer);
  timer = undefined;
  if (blinks) send('\x06'); else if (!drawn) send('\r' + ' '.repeat(20) + '\r');
  blinks = 0;
  drawn = true;
}

// --- one question ---
function wrapper(print) {       // wrap words at the screen edge
  let column = 0;
  return s => {
    for (const w of clean(s).match(/\n| *[^ \n]+| +/g) || []) {
      if (w === '\n') { print('\r\n'); column = 0; continue; }
      const wrap = column && column + w.length > 79;
      const t = wrap ? w.trimStart() : w;
      print((wrap ? '\r\n' : '') + t);
      column = (wrap ? 0 : column) + t.length;
    }
  };
}
// The child should not inherit the identity of a Claude session running us
const env = { ...Object.fromEntries(Object.entries(process.env).filter(([k]) =>
  !/^CLAUDECODE$|^CLAUDE_CODE_(MESSAGING|SESSION|ENTRYPOINT|SSE)/.test(k))), MCP_TOOL_TIMEOUT: '120000' };

let session, child;
function ask(text) {
  const box = { type: 'http', url: `http://127.0.0.1:${server.address().port}${secret}` };
  const args = ['-p', '--output-format', 'stream-json', '--include-partial-messages', '--verbose',
    '--tools', '', '--strict-mcp-config', '--mcp-config', JSON.stringify({ mcpServers: { box } }),
    '--allowedTools', 'mcp__box__forth',
    '--setting-sources', '', '--system-prompt', system];
  if (session) args.push('--resume', session);
  const me = child = spawn(command, args, { cwd: path.join(root, 'build'), env });
  drawn = false;
  busy();
  let buffer = '', errors = '', spoke = false, fresh = true;
  const print = wrapper(s => { steady(); send(s); });
  const say = s => {
    if (me !== child) return;
    if (fresh) s = s.trimStart();
    if (!s) return;
    print(s);
    spoke = true;
    fresh = s.endsWith('\n');
  };
  const event = m => {
    if (m.session_id) session = m.session_id;
    const e = m.type === 'stream_event' && m.event;
    if (e && e.type === 'content_block_delta' && e.delta.type === 'text_delta') say(e.delta.text);
    if (e && e.type === 'content_block_stop' && !fresh) say('\n');
    if (me === child && !timer && (m.type === 'user' || e && e.type === 'content_block_stop')) busy();
    if (m.type === 'result' && !spoke && m.is_error) say(String(m.result || m.subtype) + '\n');
  };
  me.stdout.setEncoding('utf8').on('data', d => {
    buffer += d;
    const lines = buffer.split('\n');
    buffer = lines.pop();
    for (const l of lines) { let m; try { m = JSON.parse(l); } catch { continue; } event(m); }
  });
  me.stderr.on('data', d => { errors += d; });
  me.on('error', e => { errors += e.message; });
  me.on('close', status => {
    if (me !== child) return;
    if (status && !spoke) say('Claude failed: ' + errors.slice(0, 500) + '\n');
    steady();
    child = undefined;
    send('\x04');
  });
  me.stdin.on('error', () => {});
  me.stdin.end(text);
}
function stop() {
  const c = child;
  child = undefined;
  clearInterval(timer);
  timer = undefined;
  blinks = 0;
  if (c) c.kill();
}

let tries = 0;
function connect() {
  socket = net.connect(process.argv[2]);
  let line = '', up = false;
  socket.on('connect', () => { up = true; });
  socket.on('data', d => {
    for (const c of d.toString('latin1')) {
      if (c === '\x1b') {
        stop();
        line = '';
        if (waiting) { const w = waiting; waiting = undefined; w.done(); }
      }
      else if (waiting) {
        if (c !== '\x04') waiting.text += c === '\n' || c >= ' ' && c <= '~' ? c : '#';
        else { const w = waiting; waiting = undefined; w.done(); }
      } else if (c !== '\n') line += c;
      else { stop(); if (line.trim()) ask(line); else send('\x04'); line = ''; }
    }
  });
  socket.on('error', () => {});
  socket.on('close', () => {
    stop();
    if (!up && tries++ < 50) setTimeout(connect, 200);   // QEMU still starting
    else server.close(() => process.exit());
  });
}
server.listen(0, '127.0.0.1', connect);
