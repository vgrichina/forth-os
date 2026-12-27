// A synthetic trace. No network, phone or game files needed.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const {spawnSync} = require("node:child_process");

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "forth-trace-"));
const script = path.resolve(__dirname, "../tools/trace-report/render.js");
const fixture = {
  title: "Load <trace> & compare",
  summary: "</script><p>Data, even inside the script.</p>",
  loopGroups: [{id:"guest", label:"Guest"}, {id:"replay", label:"Replay"}],
  loops: [
    {id:"loop", label:"Read", group:"guest", related:[{id:"load"}], layers:{
      pseudo: {status:"explained", rows:[{id:"read", text:"value ← read32(ptr)", links:[{layer:"x86",id:"load"}]}]},
      x86: {rows:[{id:"load", text:"mov eax, [esi]", links:[{layer:"uops",id:1}]}]},
      uops: {rows:[{text:"LDX32", links:[{loop:"load",layer:"wasm",id:"w1"}]}]}
    }},
    {id:"load", label:"Load", group:"replay", layers:{
      wasm: {rows:[{id:"w1", text:"i32.load", links:[{layer:"aarch64",id:2}]}]},
      aarch64: {text:"// line one\nldr w0, [x1]"}
    }}
  ]
};

function run(data) {
  fs.writeFileSync(path.join(dir, "trace.json"), JSON.stringify(data));
  return spawnSync(process.execPath, [script, "trace.json", "report.html"],
    {cwd:dir, encoding:"utf8"});
}

try {
  const status = run(fixture);
  assert.equal(status.status, 0, status.stderr);
  const read = () => fs.readFileSync(path.join(dir,"report.html"),"utf8");
  const html = read();
  assert.match(html, /<title>Load &lt;trace&gt; &amp; compare/);
  assert(!html.includes(fixture.summary));
  const json = html.match(/<script id="dataset" type="application\/json">([\s\S]*?)<\/script>/);
  assert.deepEqual(JSON.parse(json[1]), fixture);
  assert(!/<script[^>]+src=|<link[^>]+href=/i.test(html));
  const duplicate = run({...fixture, loops:[...fixture.loops, fixture.loops[0]]});
  assert.notEqual(duplicate.status,0);
  assert.match(duplicate.stderr,/duplicate loop ID/);
  const badStep = JSON.parse(JSON.stringify(fixture));
  badStep.loops[0].layers.pseudo.rows[0].links[0].id = "absent";
  const badExplanation = run(badStep);
  assert.notEqual(badExplanation.status, 0);
  assert.match(badExplanation.stderr,/Unknown instruction loop\/x86\/absent/);
  fixture.loops[1].layers.wasm.rows[0].id = "different";
  const missing = run(fixture);
  assert.notEqual(missing.status,0);
  assert.match(missing.stderr,/Unknown instruction load\/wasm\/w1/);
  assert.equal(read(),html);
  console.log("ok   standalone trace, escaped data and validated instruction links");
} finally {
  fs.rmSync(dir,{recursive:true,force:true});
}
