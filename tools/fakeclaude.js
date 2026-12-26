#!/usr/bin/env node
// A test-only Claude Messages endpoint. The test trust store contains only its generated CA.
const assert = require('node:assert/strict'), fs = require('fs'), https = require('https'), { execFileSync } = require('child_process');
const key = 'test-assist-key', code = '2 3 + .', unusual = 'say "a"\n\\ é😀', unusualOut = '"output"\n\\ é😀';
const tool = (id, code) => ({ type: 'tool_use', id, name: 'run_forth', input: { code }, caller: { type: 'direct' } });
const thinking = '{ "type" : "thinking", "thinking" : "consider \\u00e9", "signature" : "A\\u002fB==" }';
const content = (...blocks) => '[' + blocks.map(b => typeof b === 'string' ? b : JSON.stringify(b)).join(',\n  ') + ']';
const reply = (reason, raw) => ({ status: 200, raw, body: `{"stop_reason":"${reason}","content":${raw}}` });
const answer = text => reply('end_turn', content({ type: 'text', text }));
const use = (...blocks) => reply('tool_use', content(...blocks));
const error = (status, message, retry) => ({ status, retry, body: JSON.stringify({ error: { message } }) });
// A low-effort reply may have no thinking. Keep the unusual field spelling and whitespace too.
const direct = JSON.stringify(tool('one', code)).replace('"caller":{"type":"direct"}', '"caller" : { "type" : "d\\u0069rect" }');
const one = use(direct), multi = use(thinking, tool('one', code), tool('two\"\\é', unusual), tool('three', 'bad word'));
const scenarios = {
  single: { steps: [one, answer('Five.')], result: ['5 '], final: 'Five.' },
  followup: { steps: [one, answer('Five.'), answer('Still five.')], followup: 'What was the result?', final: 'Still five.' },
  multiple: { steps: [multi, answer('Three calls finished.')], result: ['5 ', unusualOut, 'Refused'], final: 'Three calls finished.' },
  retry: { steps: [error(529, 'busy', 3), answer('Recovered.')], waits: [3000], final: 'Recovered.' },
  toolRetry: { steps: [one, error(429, 'busy'), answer('Five.')], waits: [1000], final: 'Five.' },
  toolReconnect: { steps: [one, { status: 0, body: '' }, answer('Five.')], waits: [1000], final: 'Five.' },
  mixedRetry: { steps: [{ status: 0, body: '' }, error(529, 'busy'), answer('Recovered.')], waits: [1000, 2000], final: 'Recovered.' },
  disconnected: { steps: [{ status: 0, body: '' }, answer('Reconnected.')], waits: [1000], final: 'Reconnected.' },
  disconnectedLimit: { steps: Array.from({ length: 3 }, () => ({ status: 0, body: '' })), waits: [1000, 2000], final: 'No connection.' },
  unauthorized: { steps: [error(401, 'Invalid key')], final: 'Invalid key' },
  forbidden: { steps: [error(403, 'Forbidden')], final: 'Forbidden' },
  badrequest: { steps: [error(400, 'Bad request')], final: 'Bad request' },
  redacted: { steps: [error(401, `Invalid ${key}`)], final: 'Response contained the API key.' },
  escapedKey: { steps: [{ status: 401, body: '{"error":{"message":"Invalid t\\u0065st-assist-key"}}' }], final: 'Response contained the API key.' },
  secretTool: { steps: [use(tool('secret', key))], final: 'Response contained the API key.' },
  refusal: { steps: [reply('refusal', content())], final: "I can't help with that." },
  limit: { steps: Array.from({ length: 8 }, (_, i) => use(tool('t' + i, code))), final: 'I reached the eight-turn limit.' },
  pauseLimit: { steps: Array.from({ length: 8 }, () => reply('pause_turn', content(thinking))), final: 'I reached the eight-turn limit.' },
  pause: { steps: [reply('pause_turn', content(thinking, { type: 'text', text: 'Wait.' })), answer('Continued.')], final: 'Continued.' },
  tokens: { steps: [reply('max_tokens', content({ type: 'text', text: 'Partial' }))], final: 'Response reached the token limit.' },
  escaping: { steps: [answer('Quoted "answer"\nUnicode é😀')], final: 'Quoted "answer"\nUnicode é😀', question: unusual },
  answerBlocks: { steps: [reply('end_turn', content(thinking, { type: 'text', text: 'First.' }, { type: 'text', text: 'Second.' }))], final: 'First.\nSecond.' },
  overload: { steps: [error(429, 'busy'), error(503, 'busy'), error(529, 'Still busy')], waits: [1000, 2000], final: 'Still busy' },
};
function toolResult(t) {
  const value = t.input.code, r = { type: 'tool_result', tool_use_id: t.id,
    content: value === code ? '5 ' : value === unusual ? unusualOut : 'Refused' };
  if (value === 'bad word') r.is_error = true;
  return r;
}
function validate(name, index, raw, first, previousRequest) {
  const scenario = scenarios[name], body = JSON.parse(raw), previous = scenario.steps[index - 1];
  assert.equal(body.model, 'claude-opus-5-5'); assert.equal(body.max_tokens, 4096); assert.equal(body.output_config.effort, 'low');
  assert.equal(body.fallbacks, 'default'); assert.match(body.system[0].text, /imperfect speech recognizer.*sound-alikes.*clarify before making uncertain changes/); assert.equal(body.system[0].cache_control.type, 'ephemeral');
  assert.equal(body.tools.length, 1); assert.equal(body.tools[0].name, 'run_forth'); assert.equal(body.tools[0].strict, true);
  assert.deepEqual(body.tools[0].input_schema, { type: 'object', properties: { code: { type: 'string' } }, required: ['code'], additionalProperties: false });
  assert.ok(!raw.includes(key), 'key leaked into request body');
  if (first) assert.equal(raw.split('"messages":')[0], first.split('"messages":')[0], 'cached request prefix changed');
  const expected = [{ role: 'user', content: scenario.question || 'Question' }]; let rawAt = 0;
  for (const step of scenario.steps.slice(0, index)) {
    if (!step.raw) continue;
    const reason = JSON.parse(step.body).stop_reason, blocks = JSON.parse(step.raw);
    const at = raw.indexOf('"content":' + step.raw, rawAt);
    assert.ok(at >= 0, 'assistant content must be byte-identical and ordered'); rawAt = at + step.raw.length;
    expected.push({ role: 'assistant', content: blocks });
    if (reason === 'tool_use') expected.push({ role: 'user', content: blocks.filter(x => x.type === 'tool_use').map(toolResult) });
    else if (reason === 'end_turn' && scenario.followup) expected.push({ role: 'user', content: scenario.followup });
    else assert.equal(reason, 'pause_turn', 'sent a request after a completed response');
  }
  assert.deepEqual(body.messages, expected);
  if (previous && (previous.status === 0 || previous.status === 429 || previous.status >= 500))
    assert.equal(raw, previousRequest, 'retry body changed');
}
function certificate(dir) {
  fs.mkdirSync(dir, { recursive: true });
  const f = n => `${dir}/${n}`, ssl = (...args) => execFileSync('openssl', args, { stdio: 'ignore' });
  ssl('req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', f('ca.key'), '-out', f('ca.pem'), '-days', '2', '-subj', '/CN=Assist Test CA', '-addext', 'basicConstraints=critical,CA:TRUE', '-addext', 'keyUsage=critical,keyCertSign,cRLSign');
  ssl('req', '-newkey', 'rsa:2048', '-nodes', '-keyout', f('server.key'), '-out', f('server.csr'), '-subj', '/CN=a.test');
  fs.writeFileSync(f('server.ext'), 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:a.test\n');
  ssl('x509', '-req', '-in', f('server.csr'), '-CA', f('ca.pem'), '-CAkey', f('ca.key'), '-CAcreateserial', '-out', f('server.pem'), '-days', '2', '-extfile', f('server.ext'));
  const ca = fs.readFileSync(f('ca.pem'), 'utf8');
  return { key: fs.readFileSync(f('server.key')), cert: fs.readFileSync(f('server.pem')), roots: require('./roots.js').pack([ca]) };
}
function server(cert) {
  let name, requests = [], errors = [], sockets = [];
  const s = https.createServer({ key: cert.key, cert: cert.cert, minVersion: 'TLSv1.3' }, (q, r) => {
    const chunks = []; q.on('data', b => chunks.push(b)); q.on('end', () => {
      try {
        assert.equal(q.method, 'POST'); assert.equal(q.url, '/v1/messages'); assert.equal(q.headers['x-api-key'], key);
        assert.equal(q.headers['content-type'], 'application/json'); assert.equal(q.headers['anthropic-version'], '2026-10-21');
        assert.equal(q.headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
        const raw = Buffer.concat(chunks).toString(); validate(name, requests.length, raw, requests[0], requests.at(-1)); requests.push(raw); sockets.push(q.socket);
        const step = scenarios[name].steps[requests.length - 1]; assert.ok(step, 'too many requests');
        if (step.status === 0) { q.socket.destroy(); return; }
        r.writeHead(step.status, { 'content-type': 'application/json', ...(step.retry ? { 'retry-after': step.retry } : {}) }); r.end(step.body);
      } catch (e) { errors.push(e.message); r.writeHead(400); r.end('{"error":{"message":"Test validation failed"}}'); }
    });
  });
  s.keepAliveTimeout = 30000; s.on('tlsClientError', e => errors.push(e.message));
  return { s, select(n) { name = n; requests = []; errors = []; sockets = []; }, get requests() { return requests; }, get errors() { return errors; }, get sockets() { return sockets; } };
}
module.exports = { key, code, unusual, unusualOut, scenarios, validate, certificate, server };
