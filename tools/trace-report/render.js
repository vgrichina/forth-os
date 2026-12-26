#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");

const [inputPath, outputPath] = process.argv.slice(2);
if (!inputPath || !outputPath) {
  console.error("Usage: node render.js dataset.json report.html");
  process.exit(2);
}

const dataPath = path.resolve(inputPath);
const data = JSON.parse(fs.readFileSync(dataPath, "utf8"));
// Check all references before replacing an existing report. A missing
// cross-program target can otherwise go unnoticed until a reader clicks it.
const trace = new Map();
for (const loop of data.loops ?? []) {
  const key = String(loop.id);
  if (loop.id == null || !key || trace.has(key)) throw Error("Missing or duplicate loop ID " + key);
  const layers = new Map();
  for (const [layer, entry] of Object.entries(loop.layers ?? {})) {
    const ids = new Set();
    const rows = entry.rows?.length ? entry.rows : (entry.text ? entry.text.split(/\r?\n/) : []);
    rows.forEach((item, i) => {
      const id = String(item.id ?? (i + 1));
      if (!id || ids.has(id)) throw Error("Missing or duplicate row ID in " + [key, layer, id].join("/"));
      ids.add(id);
    });
    layers.set(layer, ids);
  }
  trace.set(key, layers);
}
for (const loop of data.loops ?? []) {
  for (const other of loop.related ?? []) {
    if (!trace.has(String(other.id))) throw Error("Unknown related loop " + other.id);
  }
  for (const layer of Object.values(loop.layers ?? {})) {
    for (const row of layer.rows ?? []) for (const link of row.links ?? []) {
      const key = String(link.loop ?? loop.id);
      if (!trace.get(key)?.get(link.layer)?.has(String(link.id)))
        throw Error("Unknown instruction " + [key, link.layer, link.id].join("/"));
    }
  }
}
for (const entry of data.evidence ?? []) {
  if (!entry.image || /^data:image\//.test(entry.image)) continue;
  const imagePath = path.resolve(path.dirname(dataPath), entry.image);
  const type = { ".jpg": "jpeg", ".jpeg": "jpeg", ".png": "png", ".webp": "webp", ".gif": "gif" }[path.extname(imagePath).toLowerCase()];
  if (!type) throw Error("Unsupported evidence image " + imagePath);
  entry.image = "data:image/" + type + ";base64," + fs.readFileSync(imagePath).toString("base64");
}

const stylesheet = fs.readFileSync(path.join(__dirname, "style.css"), "utf8");
const client = fs.readFileSync(path.join(__dirname, "client.js"), "utf8");
const safeData = JSON.stringify(data).replace(/[<>&\u2028\u2029]/g, (c) =>
  "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0")
);
const safeTitle = String(data.title || "Phone performance trace").replace(/[<>&"]/g, (char) =>
  ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", '"': "&quot;" })[char]
);
const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<title>${safeTitle} · Performance report</title>
<style>${stylesheet}</style>
</head>
<body>
<a class="skip" href="#main">Skip to report</a>
<header class="topbar">
  <div class="topbar-inner">
    <a href="#main" class="brand"><span class="brand-mark" aria-hidden="true"><i></i><i></i><i></i></span>Forth OS <span class="brand-detail">/ Performance</span></a>
    <nav aria-label="Report sections" id="navigation"></nav>
    <span class="capture-label" id="capture-label"></span>
  </div>
</header>
<main id="main" tabindex="-1">
  <div id="overview"></div>
  <section id="timing" class="report-section"></section>
  <section id="frames" class="report-section"></section>
  <section id="loops" class="report-section"></section>
  <section id="counters" class="report-section"></section>
  <section id="evidence" class="report-section"></section>
  <noscript><p>This report uses local JavaScript for its charts and drill-down. Enable JavaScript to view the embedded measurements.</p></noscript>
</main>
<footer><div class="footer-inner"><span>Forth OS performance report</span><a href="#main">Back to top ↑</a></div></footer>
<script id="dataset" type="application/json">${safeData}</script>
<script>${client}</script>
</body>
</html>
`;
fs.writeFileSync(path.resolve(outputPath), html);
