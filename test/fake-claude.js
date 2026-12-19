#!/usr/bin/env node
// Stands in for the claude command: same output format, no network.
let text = '';
process.stdin.on('data', d => { text += d; }).on('end', () => {
  const say = text => console.log(JSON.stringify({ type: 'stream_event', session_id: 'fake',
    event: { type: 'content_block_delta', delta: { type: 'text_delta', text } } }));
  const resumed = process.argv.includes('--resume') ? 'again' : 'first';
  say(`You said: ${text} (${resumed})\n${'word '.repeat(20)}end\n\`\`\`forth\n: SIX 2 3 * . ;\n`);
  say('SIX\n```\nTry DOIT');
  if (text.includes('slow')) setTimeout(() => {}, 60000);
});
