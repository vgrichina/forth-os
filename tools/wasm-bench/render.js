#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");

function requireValue(condition, message) {
  if (!condition) throw new Error(message);
}

function validate(profile) {
  requireValue(profile && typeof profile.title === "string", "Expected a report title");
  for (const key of ["engines", "kernels"]) {
    const rows = profile[key];
    requireValue(Array.isArray(rows) && rows.length > 0, `Expected a nonempty ${key} array`);
    const ids = new Set();
    for (const row of rows) {
      requireValue(row && typeof row.id === "string" && row.id.length && typeof row.label === "string", `Invalid item in ${key}`);
      requireValue(!ids.has(row.id), `Duplicate ${key} ID ${row.id}`);
      ids.add(row.id);
    }
  }
  const engines = new Set(profile.engines.map(({ id }) => id));
  for (const kernel of profile.kernels) {
    requireValue(kernel.variants && typeof kernel.variants === "object", `Expected variants for ${kernel.id}`);
    for (const [engine, variant] of Object.entries(kernel.variants)) {
      const name = `${kernel.id}/${engine}`;
      requireValue(engines.has(engine) && variant && Array.isArray(variant.code), `Invalid variant ${name}`);
      requireValue(Number.isInteger(variant.bytes) && variant.bytes >= 0, `Invalid byte count in ${name}`);
      for (const row of variant.code) {
        requireValue(row && Number.isInteger(row.offset) && row.offset >= 0 && typeof row.text === "string", `Invalid assembly row in ${name}`);
      }
      if (!variant.timing) continue;
      const { p10, median, p90, samples } = variant.timing;
      requireValue([p10, median, p90].every(n => Number.isFinite(n) && n >= 0) && p10 <= median && median <= p90, `Invalid timing summary in ${name}`);
      requireValue(Array.isArray(samples) && samples.every(n => Number.isFinite(n) && n >= 0), `Invalid timing samples in ${name}`);
    }
  }
}

const escapedTitle = title => title.replace(/[<>&"]/g, char => ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", '"': "&quot;" })[char]);

function render(profile) {
  validate(profile);
  const style = fs.readFileSync(path.join(__dirname, "style.css"), "utf8");
  const client = fs.readFileSync(path.join(__dirname, "client.js"), "utf8");
  const data = JSON.stringify(profile).replace(/[<>&\u2028\u2029]/g, char => `\\u${char.charCodeAt(0).toString(16).padStart(4, "0")}`);
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<title>${escapedTitle(profile.title)}</title>
<style>${style}</style>
</head>
<body>
<a class="skip" href="#workspace">Skip to comparison</a>
<header class="topbar">
  <div class="shell topbar-inner">
    <a href="#top" class="brand" aria-label="ForthOS benchmark report, back to top"><span class="mark" aria-hidden="true"><i></i><i></i><i></i></span>ForthOS<span class="brand-detail">/ Performance</span></a>
    <nav aria-label="Report sections">
      <a href="#workspace">Compare</a><a href="#timings">Timings</a><a href="#method">Method</a>
    </nav>
  </div>
</header>
<main id="top" class="shell">
  <section class="hero" aria-labelledby="title">
    <div class="hero-copy"><h1 id="title"></h1><p id="summary"></p></div>
    <dl class="capture" id="capture"></dl>
  </section>
  <div class="workspace" id="workspace" tabindex="-1">
    <aside class="sidebar" aria-label="Kernel browser">
      <div class="sidebar-head"><h2>Kernels</h2><span id="kernel-count" class="muted mono" aria-live="polite"></span></div>
      <label class="visually-hidden" for="kernel-search">Search kernels</label>
      <input type="search" id="kernel-search" placeholder="Search kernels" autocomplete="off">
      <nav id="kernel-list" aria-label="Benchmark kernels"></nav>
    </aside>
    <div class="workspace-main">
      <section aria-label="Selected kernel" id="kernel-header"></section>
      <section class="panel assembly" id="assembly" aria-labelledby="asm-heading">
        <div class="panel-head">
          <div><h2 id="asm-heading">ARM64 comparison</h2><p id="asm-caption"></p></div>
          <div class="segmented" id="view-controls" role="group" aria-label="Assembly view"><button type="button" data-view="hot">Hot loops</button><button type="button" data-view="all">Whole word</button></div>
        </div>
        <div id="engine-controls" class="engines" role="group" aria-label="Engines to compare"></div>
        <div class="compare-nav" id="compare-nav" hidden>
          <span id="compare-position" class="mono"></span>
          <div class="compare-arrows" role="group" aria-label="Scroll assembly columns">
            <button type="button" id="previous-column" class="small-button" aria-label="Previous engine column">←</button>
            <button type="button" id="next-column" class="small-button" aria-label="Next engine column">→</button>
          </div>
        </div>
        <div class="compare-scroll" id="compare" tabindex="0" role="region" aria-label="Scrollable ARM64 instructions"></div>
      </section>
      <section class="results" id="timings" aria-label="Measurements"></section>
      <section class="panel sources" id="sources" aria-label="Kernel source"></section>
    </div>
  </div>
  <section class="panel method" id="method" aria-labelledby="method-heading"></section>
  <noscript>This offline report uses JavaScript to display its embedded data.</noscript>
</main>
<footer><div class="shell footer-inner"><span>ForthOS · Wasm benchmarks</span><a href="#top">Back to top ↑</a></div></footer>
<div id="status" class="visually-hidden" role="status" aria-live="polite"></div>
<script id="profile" type="application/json">${data}</script>
<script>${client}</script>
</body>
</html>\n`;
}

if (require.main === module) {
  const [input, output] = process.argv.slice(2);
  if (!input || !output) {
    console.error("Usage: node render.js profile.json index.html");
    process.exitCode = 2;
  } else {
    try {
      fs.writeFileSync(output, render(JSON.parse(fs.readFileSync(input, "utf8"))));
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  }
}

module.exports = { render };
