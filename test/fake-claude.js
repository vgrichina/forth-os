#!/usr/bin/env node
// Stands in for the claude command: same output format and tools, no network.
const arg = name => process.argv[process.argv.indexOf(name) + 1];
const { url } = JSON.parse(arg('--mcp-config')).mcpServers.box;
const tool = async (name, args) => (await (await fetch(url, { method: 'POST', body: JSON.stringify({
  jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()).result.content[0].text;
const say = text => console.log(JSON.stringify({ type: 'stream_event', session_id: 'fake',
  event: { type: 'content_block_delta', delta: { type: 'text_delta', text } } }));
const sleep = ms => new Promise(r => setTimeout(r, ms));
let text = '';
process.stdin.on('data', d => { text += d; }).on('end', async () => {
  if (text.includes('think')) await sleep(3000);
  say(`You said: ${text} (${process.argv.includes('--resume') ? 'again' : 'first'})\n`);
  if (text.includes('draw')) say(`Got [${(await tool('forth', { code: ': SIX 2 3 * . ;\nSIX ." drawn"' })).trim()}]`);
  if (text.includes('oops')) say(`Got [${(await tool('forth', { code: '1 2\nFROB' })).trim()}]`);
  if (text.includes('look')) say((await tool('forth', { code: '.SCREEN' })).includes('claude look') ? 'I see it' : 'I see nothing');
  if (text.includes('count')) say(`Got [${(await tool('forth', { code: '1 hits +! hits @ .' })).trim()}]`);
  if (text.includes('spin')) say(`Got [${(await tool('forth', { code: ': SPIN BEGIN AGAIN ; SPIN' })).trim()}]`);
  if (text.includes('slow')) await sleep(60000);
  process.exit();
});
