#!/usr/bin/env node
// Host end of disk/sys/claude.fth: claude.js socket
// Reads a line from the guest, asks Claude Code, streams the answer back.
// Claude gets no tools here, so it can talk but cannot touch this machine.
const { spawn } = require('child_process');
const fs = require('fs');
const net = require('net');
const path = require('path');
const command = process.env.FORTH_CLAUDE || 'claude';
const root = path.join(__dirname, '..');
const read = f => `\n=== ${f}\n` + fs.readFileSync(path.join(root, f), 'utf8');

const system = `You are Claude, talking to someone who is inside forth-os, a toy
Forth OS. Your words cross a serial port to an 80x25 text screen, so be brief:
usually under 15 lines, plain ASCII, no markdown except code fences.
You have no tools. To give them something to run, put it in one \`\`\`forth block;
typing DOIT runs it. Code starts in DECIMAL, lines must be under 78 characters,
and it may only use words defined in the sources below. Note this Forth has
FOR ... NEXT and no DO ... LOOP, and IF or loops only work inside definitions.
${['DESIGN.md', 'forth/core.fth', 'forth/boot.fth', 'forth/console.fth'].map(read).join('')}`;

const ascii = { '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-', '…': '...', '•': '*', '→': '->', '\t': '  ' };
const clean = s => s.replace(/[^\n\x20-\x7e]/gu, c => ascii[c] ?? '?');

// Turn streamed markdown into screen text: wrap prose, mark code blocks
function formatter(send) {
  let column = 0, code = false, pending = '';
  const word = w => {
    if (column && column + w.trimEnd().length > 79) { send('\r\n'); column = 0; w = w.trimStart(); }
    send(w); column += w.length;
  };
  const line = (s, end) => {
    if (/^\s*```/.test(s)) { code = !code; send(code ? '\x0e' : '\x0f'); return; }
    if (code) send(s); else for (const w of s.match(/\s*\S+|\s+$/g) || []) word(w);
    if (end) { send('\r\n'); column = 0; }
  };
  return {
    add(s) {
      pending += clean(s);
      const lines = pending.split('\n');
      pending = lines.pop();
      for (const l of lines) line(l, true);
    },
    end() { if (pending) line(pending, true); if (code) send('\x0f'); },
  };
}

let session, child;
function ask(text, socket) {
  const args = ['-p', '--output-format', 'stream-json', '--include-partial-messages',
    '--verbose', '--tools', '', '--strict-mcp-config', '--setting-sources', '',
    '--system-prompt', system];
  if (session) args.push('--resume', session);
  const me = child = spawn(command, args, { cwd: path.join(root, 'build') });
  const out = formatter(s => { if (me === child) socket.write(s, 'latin1'); });
  let buffer = '', errors = '', spoke = false;
  me.stdout.setEncoding('utf8').on('data', d => {
    buffer += d;
    const lines = buffer.split('\n');
    buffer = lines.pop();
    for (const l of lines.filter(Boolean)) {
      let m;
      try { m = JSON.parse(l); } catch { continue; }
      if (m.session_id) session = m.session_id;
      const delta = m.type === 'stream_event' && m.event.delta;
      if (delta && delta.type === 'text_delta') { spoke = true; out.add(delta.text); }
      if (m.type === 'result' && !spoke) out.add(String(m.result || m.subtype));
    }
  });
  me.stderr.on('data', d => { errors += d; });
  me.on('error', e => { errors += e.message; });
  me.on('close', status => {
    if (me !== child) return;
    if (status && !spoke) out.add('\nClaude failed: ' + errors.slice(0, 500));
    out.end();
    socket.write('\x04');
    child = undefined;
  });
  me.stdin.on('error', () => {});
  me.stdin.end(text);
}
function stop() { const c = child; child = undefined; if (c) c.kill(); }

let tries = 0;
(function connect() {
  const socket = net.connect(process.argv[2]);
  let line = '', up = false;
  socket.on('connect', () => { up = true; });
  socket.on('data', d => {
    for (const c of d.toString('latin1')) {
      if (c === '\x1b') { stop(); line = ''; }
      else if (c !== '\n') line += c;
      else { stop(); if (line.trim()) ask(line, socket); else socket.write('\x04'); line = ''; }
    }
  });
  socket.on('error', () => {});
  socket.on('close', () => {
    stop();
    if (!up && tries++ < 50) setTimeout(connect, 200);   // QEMU still starting
  });
})();
