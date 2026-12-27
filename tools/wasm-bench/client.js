"use strict";

const profile = JSON.parse(document.querySelector("#profile").textContent);
const find = id => document.getElementById(id);
const fmt = new Intl.NumberFormat("en", { maximumFractionDigits: 3 });
const ratioFmt = new Intl.NumberFormat("en", { maximumFractionDigits: 2, minimumFractionDigits: 2 });
const engines = new Map(profile.engines.map(engine => [engine.id, engine]));
const kernels = new Map(profile.kernels.map(kernel => [kernel.id, kernel]));
const sources = new Map([["wat", "WAT"], ["wasm", "Wasm"], ["forth", "Forth"], ["browser", "Browser dispatch"], ["c", "C"]]);
const sections = new Set(["top", "workspace", "assembly", "timings", "sources", "method"]);
let state;

function node(tag, cls, label) {
  const item = document.createElement(tag);
  if (cls) item.className = cls;
  if (label !== undefined) item.textContent = label;
  return item;
}

function button(label, cls, action) {
  const box = node("button", cls, label);
  box.type = "button";
  box.addEventListener("click", action);
  return box;
}

function link(label, cls, href) {
  const item = node("a", cls, label);
  item.href = href;
  return item;
}

function valueText(value) {
  if (Array.isArray(value)) return value.map(valueText).join(", ");
  if (typeof value === "object" && value !== null) return JSON.stringify(value);
  return Number.isSafeInteger(value) ? fmt.format(value) : String(value ?? "");
}

function sourceText(value) {
  return Array.isArray(value) ? value.join("\n") : valueText(value);
}

function notesList(notes, cls = "notes") {
  const list = node("ul", cls);
  for (const note of notes ?? []) list.append(node("li", "", note));
  return list;
}

function variantFor(kernel, id) {
  return Object.hasOwn(kernel.variants, id) ? kernel.variants[id] : null;
}

function say(text) { find("status").textContent = text; }

async function copy(text, controller) {
  try {
    if (!navigator.clipboard) throw new Error("Clipboard API unavailable");
    await navigator.clipboard.writeText(text);
  } catch {
    const temp = node("textarea", "copy-field", text);
    document.body.append(temp);
    temp.select();
    const copied = document.execCommand("copy");
    temp.remove();
    controller.focus();
    if (!copied) { say("Clipboard unavailable. Select the text to copy it."); return; }
  }
  say("Copied to clipboard");
  controller.classList.add("copied");
  window.setTimeout(() => controller.classList.remove("copied"), 1300);
}

function copyButton(label, text) {
  const item = button(label, "small-button copy", () => copy(text, item));
  return item;
}

function hashFor(next) {
  const hash = new URLSearchParams();
  hash.set("kernel", next.kernel);
  for (const id of next.compare) hash.append("engine", id);
  hash.set("view", next.view);
  if (next.source) hash.set("source", next.source);
  if (next.reference) hash.set("ref", next.reference);
  if (next.at) {
    hash.set("at", next.at.id);
    hash.set("offset", next.at.offset.toString(16));
  }
  if (next.section) hash.set("section", next.section);
  return "#" + hash;
}

function defaults(kernel) {
  const available = profile.engines.filter(({ id }) => variantFor(kernel, id));
  const first = ["before", "forth", "wasm2c"].filter(id => variantFor(kernel, id) && engines.has(id));
  for (const { id } of available) if (first.length < 3 && !first.includes(id)) first.push(id);
  const marked = available.some(({ id }) => variantFor(kernel, id).code.some(row => row.hot));
  return { kernel: kernel.id, compare: first.length ? first : [profile.engines[0].id], view: marked ? "hot" : "all",
    source: [...sources.keys()].find(key => kernel[key]) ?? null, reference: null, at: null, section: null };
}

function readHash() {
  const fragment = location.hash.slice(1);
  if (state && sections.has(fragment)) return { ...state, section: fragment, at: null };
  const params = new URLSearchParams(fragment);
  const kernel = kernels.get(params.get("kernel")) ?? profile.kernels[0];
  const next = defaults(kernel);
  const selected = [...new Set(params.getAll("engine"))].filter(id => engines.has(id) && variantFor(kernel, id));
  if (selected.length) next.compare = selected;
  if (["hot", "all"].includes(params.get("view"))) next.view = params.get("view");
  const source = params.get("source");
  if (sources.has(source) && kernel[source]) next.source = source;
  if (engines.has(params.get("ref"))) next.reference = params.get("ref");
  const id = params.get("at");
  const offset = /^[\da-f]+$/i.test(params.get("offset") ?? "") ? Number.parseInt(params.get("offset"), 16) : null;
  if (variantFor(kernel, id)?.code.some(row => row.offset === offset)) {
    next.at = { id, offset };
    if (!next.compare.includes(id)) next.compare.push(id);
  }
  const section = params.get("section") || fragment;
  if (sections.has(section)) next.section = section;
  return next;
}

function update(next, { replace = false, parts = "all", move = false } = {}) {
  state = next;
  history[replace ? "replaceState" : "pushState"](null, "", hashFor(state));
  draw(parts);
  if (move) navigateToState();
}

function navigateToState() {
  if (state.at) {
    const match = [...find("compare").querySelectorAll(".asm-row")].find(row =>
      row.dataset.engine === state.at.id && Number(row.dataset.offset) === state.at.offset);
    if (match) {
      match.scrollIntoView({ block: "center", inline: "nearest" });
      return;
    }
    const column = [...find("compare").querySelectorAll(".code-column")].find(el => el.dataset.engine === state.at.id);
    (column ?? find("assembly")).scrollIntoView({ block: "nearest", inline: "nearest" });
  } else if (state.section) {
    find(state.section)?.scrollIntoView({ block: "start" });
  }
}

function changedView(view) {
  if (state.view === view) return;
  update({ ...state, view, at: null }, { replace: true, parts: "assembly" });
}

function drawIntro() {
  find("title").textContent = profile.title;
  find("summary").textContent = profile.summary ?? "";
  find("summary").hidden = !profile.summary;
  const capture = find("capture");
  if (profile.device) capture.append(node("dt", "", "Device"), node("dd", "", profile.device));
  if (profile.wasmSha256) {
    const digest = node("dd", "digest");
    digest.append(node("code", "", profile.wasmSha256), copyButton("Copy", profile.wasmSha256));
    capture.append(node("dt", "", "Wasm SHA-256"), digest);
  }
  if (!capture.children.length) capture.hidden = true;
  const method = find("method");
  method.append(node("h2", "", "Method and engine notes"), node("p", "muted",
    "Timings are phone measurements in nanoseconds per round. The timing ratio divides the reference median by the selected engine’s median. Listed code bytes describe the full code supplied for each variant."));
  if (profile.notes?.length) method.append(notesList(profile.notes));
  const list = node("dl", "engine-methods");
  for (const engine of profile.engines) {
    if (!engine.detail) continue;
    list.append(node("dt", "", engine.label), node("dd", "", engine.detail));
  }
  if (list.children.length) method.append(list);
}

function browserComparison() {
  return state.compare.includes("chain") && state.compare.includes("chainbase") &&
    !(state.compare.includes("before") && state.compare.includes("forth"));
}

function displayedTimings(kernel) {
  const ids = browserComparison() ? ["chainbase", "chain"] : ["before", "forth"];
  return ids.map(id => variantFor(kernel, id)?.timing);
}

function drawKernels() {
  const query = find("kernel-search").value.toLowerCase().trim();
  const words = query.split(/\s+/);
  const matching = profile.kernels.filter(kernel => words.every(word => [kernel.label, kernel.id, kernel.logic]
    .join(" ").toLowerCase().includes(word)));
  find("kernel-count").textContent = query ? `${matching.length} / ${profile.kernels.length}` : String(matching.length);
  const list = find("kernel-list");
  list.replaceChildren();
  for (const kernel of matching) {
    const next = { ...defaults(kernel), section: "workspace" };
    const keep = state.compare.filter(id => variantFor(kernel, id));
    if (keep.length) next.compare = keep;
    if (variantFor(kernel, state.reference)?.timing) next.reference = state.reference;
    if (state.source && kernel[state.source]) next.source = state.source;
    const entry = link(kernel.label, "kernel-link", hashFor(next));
    const [old, current] = displayedTimings(kernel);
    if (old && current) {
      const gain = ratioFmt.format(old.median / current.median) + "×";
      const tag = node("span", "gain mono", gain);
      entry.title = `${kernel.label} · ${old.median.toFixed(2)} → ${current.median.toFixed(2)} ns per round`;
      entry.append(tag);
    }
    if (kernel.id === state.kernel) entry.setAttribute("aria-current", "true");
    entry.addEventListener("click", event => {
      if (event.button || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (state.kernel === kernel.id) return;
      update(next, { move: true });
      [...list.querySelectorAll(".kernel-link")].find(item => item.getAttribute("aria-current"))?.focus({ preventScroll: true });
    });
    list.append(entry);
  }
  if (!matching.length) list.append(node("p", "empty", "No matching kernels."));
}

function drawKernelHeader(kernel) {
  const header = find("kernel-header");
  const title = node("div", "kernel-title");
  title.append(node("h2", "", kernel.label));
  const actions = node("div", "kernel-actions");
  const browser = browserComparison();
  if (kernel.variants.chain && kernel.variants.chainbase) {
    const toggle = button(browser ? "Compare standalone" : "Compare browser", "small-button", () => {
      const compare = browser ? ["before", "forth", "wasm2c"] : ["chainbase", "chain", "wasm2c"];
      update({ ...state, compare, reference: compare[0], source: browser ? "forth" : "browser", at: null });
      find("compare-path").focus({ preventScroll: true });
    });
    toggle.id = "compare-path";
    actions.append(toggle);
  }
  if ([...sources.keys()].some(id => kernel[id])) actions.append(link("Source ↓", "small-button", "#sources"));
  const share = button("Copy link", "small-button copy", () => {
    const url = new URL(location.href);
    url.hash = hashFor({ ...state, section: "workspace", at: null });
    copy(url.href, share);
  });
  actions.append(share);
  title.append(actions);
  header.replaceChildren(title);
  if (kernel.logic) header.append(node("p", "kernel-logic", kernel.logic));
  const info = node("dl", "kernel-info");
  for (const [name, value] of [["n", kernel.n], ["Work unit", kernel.unit], ["Result", kernel.result]]) {
    if (value === undefined || value === null || value === "") continue;
    const pair = node("div", "info-pair");
    pair.append(node("dt", "", name), node("dd", "mono", valueText(value)));
    info.append(pair);
  }
  const [old, now] = displayedTimings(kernel);
  if (old && now) {
    const pair = node("div", "info-pair timing-info");
    pair.append(node("dt", "", browser ? "Browser" : "Standalone"), node("dd", "mono",
      `${old.median.toFixed(2)} → ${now.median.toFixed(2)} ns  ·  ${ratioFmt.format(old.median / now.median)}×`));
    info.append(pair);
  }
  if (info.children.length) header.append(info);
  if (kernel.notes?.length) {
    const details = node("details", "kernel-notes");
    details.append(node("summary", "", "Kernel notes"), notesList(kernel.notes));
    header.append(details);
  }
}

function hex(number) { return number.toString(16).padStart(4, "0"); }

function isSelectedOffset(id, row) {
  return state.at?.id === id && state.at.offset === row.offset;
}

function instructionRow(id, row) {
  const item = node("div", `asm-row${row.hot ? " hot" : ""}${isSelectedOffset(id, row) ? " selected-line" : ""}`);
  item.dataset.engine = id;
  item.dataset.offset = row.offset;
  const next = { ...state, at: { id, offset: row.offset }, section: "assembly" };
  const offset = link(`+${hex(row.offset)}`, "offset", hashFor(next));
  offset.title = `Link to ${engines.get(id).label} at +0x${hex(row.offset)}`;
  if (isSelectedOffset(id, row)) offset.setAttribute("aria-current", "location");
  const code = node("code", "instruction", row.text);
  if (row.hex) code.title = row.hex;
  item.append(offset, code);
  if (row.note) item.append(node("p", "row-note", row.note));
  return item;
}

function assemblyColumn(kernel, id) {
  const engine = engines.get(id);
  const variant = variantFor(kernel, id);
  const column = node("article", "code-column");
  column.dataset.engine = id;
  if (id === "forth") column.classList.add("is-forth");
  const head = node("header", "column-head");
  const heading = node("div", "column-title");
  heading.append(node("h3", "", engine.label));
  if (variant) {
    const source = variant.code.map(row => `+${hex(row.offset)}  ${row.hex ? row.hex + "  " : ""}${row.text}${row.note ? "  // " + row.note : ""}`).join("\n");
    if (source) {
      const copyCode = copyButton("Copy code", source);
      copyCode.setAttribute("aria-label", `Copy ${engine.label} whole-word assembly`);
      heading.append(copyCode);
    }
  }
  const count = variant?.code.filter(line => line.hot).length;
  const subhead = (count ? count + " loop instructions  ·  " : "") + (variant ? fmt.format(variant.bytes) + " B total" : "No variant");
  head.append(heading, node("p", "column-sub mono", subhead));
  column.append(head);
  if (!variant || !variant.code.length) {
    column.append(node("p", "empty", variant ? "No instructions supplied." : "No code captured for this engine."));
    return column;
  }
  const scroll = node("div", "instructions");
  let omitted = 0;
  const emitGap = () => {
    if (!omitted) return;
    scroll.append(node("p", "code-gap", `${fmt.format(omitted)} ${omitted === 1 ? "line" : "lines"} omitted`));
    omitted = 0;
  };
  const hasHot = variant.code.some(row => row.hot || isSelectedOffset(id, row));
  if (state.view === "hot" && !hasHot) {
    scroll.append(node("p", "empty", "No hot instructions marked for this engine."));
    scroll.append(button("View whole word", "text-button", () => changedView("all")));
  } else {
    for (const row of variant.code) {
      if (state.view === "hot" && !row.hot && !isSelectedOffset(id, row)) { omitted++; continue; }
      emitGap();
      scroll.append(instructionRow(id, row));
    }
    emitGap();
  }
  column.append(scroll);
  if (variant.notes?.length) {
    const notes = node("details", "variant-notes");
    notes.append(node("summary", "", "Variant notes"), notesList(variant.notes));
    column.append(notes);
  }
  return column;
}

const engineButtons = new Map();
for (const engine of profile.engines) {
  const control = button(engine.label, "engine-chip", () => {
    const compare = state.compare.includes(engine.id) ? state.compare.filter(id => id !== engine.id) : [...state.compare, engine.id];
    if (!compare.length) { say("Keep at least one engine visible."); return; }
    update({ ...state, compare, at: null }, { replace: true, parts: "comparison" });
  });
  control.title = engine.detail ?? "";
  control.dataset.engine = engine.id;
  find("engine-controls").append(control);
  engineButtons.set(engine.id, control);
}

function columnPositions() {
  const scroll = find("compare");
  const start = scroll.getBoundingClientRect().left;
  return [...scroll.querySelectorAll(".code-column")].map(column =>
    Math.max(0, Math.round(column.getBoundingClientRect().left - start + scroll.scrollLeft)));
}

function updateCompareNav() {
  const scroll = find("compare");
  const limit = scroll.scrollWidth - scroll.clientWidth;
  find("compare-nav").hidden = limit < 2;
  if (limit < 2) return;
  const positions = columnPositions();
  const atEnd = scroll.scrollLeft >= limit - 2;
  const index = atEnd ? state.compare.length - 1 : Math.max(0, positions.findLastIndex(offset => offset <= scroll.scrollLeft + 2));
  find("compare-position").textContent = `${index + 1} of ${state.compare.length} · ${engines.get(state.compare[index]).label}`;
  find("previous-column").disabled = scroll.scrollLeft < 2;
  find("next-column").disabled = atEnd;
}

function stepColumn(direction) {
  const scroll = find("compare");
  const limit = scroll.scrollWidth - scroll.clientWidth;
  const positions = [...new Set(columnPositions().map(offset => Math.min(offset, limit)))];
  const left = direction > 0 ? positions.find(offset => offset > scroll.scrollLeft + 2) :
    positions.findLast(offset => offset < scroll.scrollLeft - 2);
  if (left !== undefined) scroll.scrollTo({ left });
}

function drawAssembly(kernel) {
  for (const [id, control] of engineButtons) {
    control.hidden = !variantFor(kernel, id);
    control.setAttribute("aria-pressed", state.compare.includes(id));
  }
  for (const mode of find("view-controls").querySelectorAll("button")) mode.setAttribute("aria-pressed", mode.dataset.view === state.view);
  find("asm-caption").textContent = state.view === "hot" ? "Counts include all highlighted paths and unrolled copies. Offsets are relative to each function." :
    "Offsets are in bytes from each function entry. The supplied listing may include cold paths, traps, and metadata.";
  const region = find("compare");
  const left = region.scrollLeft;
  const top = region.scrollTop;
  const columns = node("div", "code-grid");
  columns.style.setProperty("--columns", state.compare.length);
  for (const id of state.compare) columns.append(assemblyColumn(kernel, id));
  region.replaceChildren(columns);
  region.scrollLeft = left;
  region.scrollTop = top;
  updateCompareNav();
}

function pct(value, max) { return `${max > 0 ? 100 * value / max : 0}%`; }

function timingRow(id, timing, reference, max) {
  const row = node("div", "timing-row");
  row.append(node("span", "measurement-engine", engines.get(id).label));
  if (!timing) {
    row.append(node("span", "unmeasured", "Unmeasured"));
    return row;
  }
  const track = node("div", "timing-track");
  track.setAttribute("aria-hidden", "true");
  const range = node("i", "timing-range");
  range.style.left = pct(timing.p10, max);
  range.style.width = pct(timing.p90 - timing.p10, max);
  const median = node("i", "timing-median");
  median.style.left = pct(timing.median, max);
  track.append(range, median);
  const readout = node("span", "time-readout mono", fmt.format(timing.median));
  readout.append(node("small", "", `${fmt.format(timing.p10)}–${fmt.format(timing.p90)}`));
  const speed = reference?.median > 0 && timing.median > 0 ? ratioFmt.format(reference.median / timing.median) + "×" : "—";
  row.append(track, readout, node("span", "speed mono", speed));
  return row;
}

function browserTimings(calls) {
  const card = node("article", "panel timing-card browser-times");
  const title = node("div", "result-head");
  title.append(node("h2", "", "JS → Wasm on the phone"));
  card.append(title, node("p", "muted", "1,000 calls × 1 round each · median of five runs, in milliseconds"));
  const table = node("table", "");
  const head = table.createTHead().insertRow();
  for (const name of ["Module", "Before", "After", "Speedup"]) head.append(node("th", "", name));
  const body = table.createTBody();
  const samples = node("details", "sample-panel");
  samples.append(node("summary", "", "Call measurements and revisions"));
  for (const { size, baseline, optimized, before, after } of calls) {
    const [a, b] = [before, after].map(list => [...list].sort((x, y) => x - y)[2]);
    const row = body.insertRow();
    row.append(node("th", "", fmt.format(size) + " functions"));
    for (const value of [a, b]) row.append(node("td", "mono", ratioFmt.format(value)));
    row.append(node("td", "mono", ratioFmt.format(a / b) + "×"));
    samples.append(node("div", "sample-heading", fmt.format(size) + " functions"));
    for (const [rev, list] of [[baseline, before], [optimized, after]])
      samples.append(node("p", "mono raw-samples", rev + "   " + list.map(x => fmt.format(x)).join(" · ") + " ms"));
  }
  card.append(table, node("p", "", "The caller is a JS loop on an isolated browser page. Each call passes four integers. The larger module adds 248 unused functions to select on-demand compilation. Both tests check the final result outside the timer."), samples);
  return card;
}

function drawResults(kernel) {
  const results = find("timings");
  const timings = node("article", "panel timing-card");
  const timeHead = node("div", "result-head");
  const title = node("div", "");
  title.append(node("h2", "", "Phone timing"), node("p", "muted", "Median and p10–p90 · ns per round"));
  timeHead.append(title);
  const refs = profile.engines.filter(({ id }) => variantFor(kernel, id)?.timing?.median > 0);
  const fallback = browserComparison() ? "chainbase" : "before";
  const ref = refs.find(({ id }) => id === state.reference) ?? refs.find(({ id }) => id === fallback) ?? refs[0];
  const timingById = id => variantFor(kernel, id)?.timing;
  if (ref) {
    const picker = node("label", "reference-picker", "Ratio vs");
    const select = node("select", "");
    select.id = "timing-reference";
    for (const { id, label } of refs) {
      const option = node("option", "", label);
      option.value = id;
      option.selected = id === ref.id;
      select.append(option);
    }
    select.addEventListener("change", () => {
      update({ ...state, reference: select.value }, { replace: true, parts: "results" });
      find("timing-reference")?.focus({ preventScroll: true });
    });
    picker.append(select);
    timeHead.append(picker);
  }
  timings.append(timeHead);
  const measured = state.compare.filter(id => timingById(id));
  if (!measured.length) {
    timings.append(node("p", "result-empty", "No phone measurements for the selected engines."));
  } else {
    const max = Math.max(...measured.map(id => timingById(id).p90));
    const legend = node("div", "timing-row timing-labels");
    const scale = node("span", "scale-label mono");
    scale.append(node("span", "", "0"), node("span", "", fmt.format(max)));
    legend.append(node("span", "", "Engine"), scale, node("span", "", "Median / range"), node("span", "", "Ratio"));
    timings.append(legend);
    for (const id of state.compare) timings.append(timingRow(id, timingById(id), ref ? timingById(ref.id) : null, max));
    const samples = node("details", "sample-panel");
    samples.append(node("summary", "", "Raw samples (ns per round)"));
    for (const id of measured) {
      const values = timingById(id).samples;
      const heading = node("p", "sample-heading", `${engines.get(id).label} · ${values.length} samples`);
      const block = node("p", "raw-samples mono", values.map(value => String(value)).join(", "));
      samples.append(heading, block);
    }
    timings.append(samples);
  }

  const sizes = node("article", "panel size-card");
  const sizeHead = node("div", "result-head");
  const sizeTitle = node("div", "");
  sizeTitle.append(node("h2", "", "Code size"), node("p", "muted", "Whole word · bytes"));
  sizeHead.append(sizeTitle);
  sizes.append(sizeHead);
  const largest = Math.max(0, ...state.compare.map(id => variantFor(kernel, id)?.bytes ?? 0));
  for (const id of state.compare) {
    const variant = variantFor(kernel, id);
    const row = node("div", "size-row");
    const label = node("div", "size-label");
    label.append(node("span", "measurement-engine", engines.get(id).label), node("span", "mono", variant ? `${fmt.format(variant.bytes)} B` : "—"));
    row.append(label);
    if (variant) {
      const track = node("div", "size-track");
      track.setAttribute("aria-hidden", "true");
      const bar = node("div", "size-bar");
      bar.style.width = pct(variant.bytes, largest);
      track.append(bar);
      row.append(track);
    }
    sizes.append(row);
  }
  results.replaceChildren(timings, sizes);
  if (kernel.calls) results.append(browserTimings(kernel.calls));
}

function drawSources(kernel) {
  const panel = find("sources");
  const available = [...sources].filter(([id]) => kernel[id]);
  panel.hidden = !available.length;
  if (!available.length) return;
  const source = available.find(([id]) => id === state.source)?.[0] ?? available[0][0];
  const contents = sourceText(kernel[source]);
  const head = node("div", "panel-head");
  head.append(node("h2", "", "Kernel source"), copyButton("Copy source", contents));
  const controls = node("div", "segmented source-controls");
  controls.setAttribute("role", "group");
  controls.setAttribute("aria-label", "Source format");
  for (const [id, label] of available) {
    const option = button(label, "", () => {
      update({ ...state, source: id }, { replace: true, parts: "sources" });
      find(`source-${id}`)?.focus({ preventScroll: true });
    });
    option.id = `source-${id}`;
    option.setAttribute("aria-pressed", id === source);
    controls.append(option);
  }
  const listing = node("pre", "source-code");
  listing.tabIndex = 0;
  listing.setAttribute("aria-label", `${sources.get(source)} source`);
  listing.append(node("code", "", contents));
  panel.replaceChildren(head, controls, listing);
}

function draw(parts) {
  const kernel = kernels.get(state.kernel);
  if (parts === "all" || parts === "comparison") drawKernels();
  if (["all", "comparison"].includes(parts)) drawKernelHeader(kernel);
  if (["all", "assembly", "comparison"].includes(parts)) drawAssembly(kernel);
  if (["all", "comparison", "results"].includes(parts)) drawResults(kernel);
  if (["all", "sources"].includes(parts)) drawSources(kernel);
}

find("kernel-search").addEventListener("input", drawKernels);
find("compare").addEventListener("scroll", updateCompareNav, { passive: true });
find("previous-column").addEventListener("click", () => stepColumn(-1));
find("next-column").addEventListener("click", () => stepColumn(1));
new ResizeObserver(updateCompareNav).observe(find("compare"));
find("view-controls").addEventListener("click", event => {
  const mode = event.target.closest("button[data-view]");
  if (mode) changedView(mode.dataset.view);
});
document.addEventListener("click", event => {
  const anchor = event.target.closest("a");
  if (!anchor || event.button || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  if (anchor.classList.contains("offset")) {
    event.preventDefault();
    const row = anchor.closest(".asm-row");
    const at = { id: row.dataset.engine, offset: Number(row.dataset.offset) };
    update({ ...state, at, section: "assembly" }, { parts: "assembly", move: true });
    [...find("compare").querySelectorAll(".selected-line .offset")][0]?.focus({ preventScroll: true });
    return;
  }
  const section = anchor.getAttribute("href")?.slice(1);
  if (sections.has(section)) {
    event.preventDefault();
    update({ ...state, at: null, section }, { parts: "section", move: true });
    if (anchor.classList.contains("skip")) find(section)?.focus({ preventScroll: true });
  }
});
window.addEventListener("hashchange", () => {
  state = readHash();
  draw("all");
  navigateToState();
});

drawIntro();
state = readHash();
draw("all");
if (location.hash) window.requestAnimationFrame(navigateToState);
