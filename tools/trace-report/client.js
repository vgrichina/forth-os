"use strict";

const data = JSON.parse(document.getElementById("dataset").textContent);
const byId = (id) => document.getElementById(id);
const format = new Intl.NumberFormat("en-US", { maximumFractionDigits: 3 });
const percent = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
const num = (value) => typeof value === "number" ? format.format(value) : (value ?? "—");
const pct = (value) => percent.format(value) + "%";
const visibleLayers = [
  ...((data.loops ?? []).some((loop) => loop.layers?.pseudo) ? [["pseudo", "Pseudocode"]] : []),
  ["x86", "x86"],
  ["uops", "Wine uops"],
  ["wasm", "Wasm"],
  ["forth", "Forth"],
  ["aarch64", "AArch64"]
];
const layerNames = new Map(visibleLayers);
const statuses = { explained: "Explained", measured: "Measured", captured: "Captured", static: "Static", missing: "Unavailable" };
const evidenceItems = data.evidence ?? [];
const evidenceById = new Map(evidenceItems.map((item) => [String(item.id), item]));

function node(tag, className, value) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (value !== null && value !== undefined) element.textContent = String(value);
  return element;
}

function append(parent, tag, className, text) {
  const element = node(tag, className, text);
  parent.append(element);
  return element;
}

function button(className, label, onClick) {
  const element = node("button", className, label);
  element.type = "button";
  element.addEventListener("click", onClick);
  return element;
}

function anchor(parent, label, href) {
  const element = append(parent, "a", "", label);
  element.href = href;
  return element;
}

function header(section, title, description, navigation = title) {
  const intro = append(section, "header", "section-header");
  const heading = append(intro, "h2", "", title);
  heading.id = section.id + "-title";
  section.setAttribute("aria-labelledby", heading.id);
  if (description) append(intro, "p", "", description);
  anchor(byId("navigation"), navigation, "#" + section.id);
}

function evidenceHref(id) {
  return "#evidence-" + encodeURIComponent(id);
}

function citations(parent, references) {
  if (!references) return;
  const refList = Array.isArray(references) ? references : [references];
  const line = append(parent, "p", "trace-source");
  line.append(document.createTextNode("Evidence "));
  refList.forEach((reference, index) => {
    if (index) line.append(document.createTextNode(" · "));
    const item = evidenceById.get(String(reference));
    if (item) anchor(line, item.title, evidenceHref(reference));
    else line.append(document.createTextNode(reference));
  });
}

function renderOverview() {
  const root = byId("overview");
  const cover = evidenceItems.find((item) => item.image && item.cover) ??
    evidenceItems.find((item) => item.image);
  const hero = append(root, "div", cover ? "hero" : "hero no-figure");
  const text = append(hero, "div", "hero-copy");
  if (data.subtitle || data.device) append(text, "p", "hero-kicker", data.subtitle || data.device);
  append(text, "h1", "", data.title ?? "Phone performance trace");
  if (data.summary) append(text, "p", "hero-summary", data.summary);
  if (cover) {
    const figure = append(hero, "figure", "hero-figure");
    const link = anchor(figure, "", evidenceHref(cover.id));
    const image = append(link, "img");
    image.src = cover.image;
    image.alt = cover.alt ?? cover.title;
    if (cover.coverPosition) {
      figure.classList.add("is-cropped");
      image.style.objectPosition = cover.coverPosition;
    }
    append(figure, "figcaption", "", cover.coverCaption ?? cover.caption ?? cover.title);
  }
  if (data.captured) byId("capture-label").textContent = data.captured;
  if (!data.metrics?.length) return;
  const metrics = append(root, "div", "metrics");
  for (const item of data.metrics) {
    const metric = append(metrics, "article", "metric");
    append(metric, "h2", "metric-label", item.label);
    const value = append(metric, "p", "metric-value", num(item.value));
    if (item.unit) append(value, "span", "metric-unit", item.unit);
    if (item.detail) append(metric, "p", "metric-detail", item.detail);
  }
}

function captureCards(root, groups, label, render) {
  const controls = [];
  let switcher;
  if (groups.length > 1) {
    const panel = append(root, "div", "card cohort-panel");
    switcher = append(panel, "div", "cohort-buttons");
    switcher.setAttribute("role", "group");
    switcher.setAttribute("aria-label", label);
  }
  function select(index) {
    for (const [i, [control, card]] of controls.entries()) {
      control.setAttribute("aria-pressed", String(index === i));
      card.hidden = index !== i;
    }
  }
  for (const [index, group] of groups.entries()) {
    const card = append(root, "div", "card chart-card");
    card.id = root.id + "-capture-" + index;
    if (switcher) {
      const control = button("cohort-button", group.label ?? ("Capture " + (index + 1)), () => select(index));
      control.setAttribute("aria-controls", card.id);
      switcher.append(control);
      controls.push([control, card]);
    }
    render(card, group);
  }
  select(0);
}

function renderTiming() {
  const root = byId("timing");
  const timing = data.timing;
  const groups = [timing, ...(timing?.groups ?? [])].filter((group) => group?.buckets?.length);
  if (!groups.length) {
    root.hidden = true;
    return;
  }
  header(root, timing.title ?? "Where the time went", timing.description, "Wall time");
  captureCards(root, groups, "Timing captures", (card, group) => timingGrid(card, group, groups.length > 1));
}

function timingGrid(card, timing, compare) {
  const head = append(card, "div", "chart-head");
  append(head, "h3", "", timing.label ?? "Exclusive wall time");
  const buckets = timing.buckets.filter((bucket) => Number.isFinite(bucket.value) && bucket.value >= 0);
  const sum = buckets.reduce((total, bucket) => total + bucket.value, 0);
  const total = timing.total ?? sum;
  const unit = timing.unit ?? "ms";
  append(head, "span", "subtle mono", num(total) + " " + unit + " window");
  if (timing.note) append(card, "p", "subtle", timing.note);
  const stack = append(card, "div", "stack");
  stack.setAttribute("role", "group");
  stack.setAttribute("aria-label", "Wall time composition");
  const detail = append(card, "div", "timing-detail");
  detail.setAttribute("aria-live", "polite");
  const rows = append(card, "div", "bucket-rows");
  const ranked = buckets.slice().sort((a, b) => b.value - a.value);
  const chartScale = Math.max(total, sum, 1);
  const max = compare ? chartScale : Math.max(1, ...buckets.map((bucket) => bucket.value));
  const members = new Map();
  function select(bucket) {
    for (const [key, controls] of members) {
      for (const control of controls) control.setAttribute("aria-pressed", String(key === bucket));
    }
    detail.replaceChildren(node("strong", "", bucket.label), document.createTextNode(
      " · " + num(bucket.value) + " " + unit +
      (total > 0 ? " · " + pct(bucket.value / total * 100) + " of window" : "") +
      (bucket.calls != null ? " · " + num(bucket.calls) + " " + (timing.countLabel ?? "calls") : "") +
      (bucket.detail ? " · " + bucket.detail : "")
    ));
  }
  for (const bucket of buckets) {
    const controls = [];
    if (bucket.value > 0) {
      const segment = button("stack-segment", null, () => select(bucket));
      segment.style.flex = "0 0 " + bucket.value / chartScale * 100 + "%";
      segment.dataset.group = bucket.group ?? "other";
      segment.title = bucket.label + " · " + num(bucket.value) + " " + unit;
      segment.setAttribute("aria-label", segment.title);
      controls.push(segment);
      stack.append(segment);
    }
    members.set(bucket, controls);
  }
  for (const bucket of ranked) {
    const row = button("bucket-row", null, () => select(bucket));
    const name = append(row, "span", "bucket-name");
    append(name, "span", "dot").dataset.group = bucket.group ?? "other";
    name.append(document.createTextNode(bucket.label));
    const track = append(row, "span", "bucket-track");
    const fill = append(track, "span", "bucket-fill");
    fill.dataset.group = bucket.group ?? "other";
    fill.style.width = bucket.value / max * 100 + "%";
    append(row, "span", "bucket-number", num(bucket.value) + " " + unit);
    append(row, "span", "bucket-number", total > 0 ? pct(bucket.value / total * 100) : "—");
    members.get(bucket).push(row);
    rows.append(row);
  }
  if (ranked.length) select(ranked[0]);
  if (Math.abs(sum - total) > Number.EPSILON * Math.max(1, total)) {
    append(card, "p", "subtle", timing.rounding ?? ("Bucket sum " + num(sum) + " " + unit + " across the " + num(total) + " " + unit + " reported window."));
  }
  citations(card, timing.evidence);
}

const frameColumns = [
  ["frame", "Frame"], ["ms", "Interval ms"], ["draws", "Draws"], ["glTrips", "GL trips"],
  ["glMs", "GL ms"], ["drawMs", "Draw ms"], ["readbackMs", "Readback ms"],
  ["errors", "Errors (cum.)"], ["panelMs", "Until panel ms"], ["waitMs", "Wait ms"],
  ["copyMs", "Copy ms"], ["waitCopyMs", "Wait / copy ms"]
];

function frameGrid(card, group, max) {
  const items = group.items ?? [];
  if (!items.length) return;
  const complete = items.filter((item) => !item.partial && Number.isFinite(item.ms) && item.ms > 0);
  const mean = complete.length ? complete.reduce((total, item) => total + item.ms, 0) / complete.length : null;
  const top = append(card, "div", "chart-head");
  append(top, "h3", "", group.label ?? "Frame intervals");
  append(top, "span", "subtle mono", mean === null ? "No complete intervals" :
    num(mean) + " ms mean · " + num(1000 / mean) + " FPS · " + complete.length + " complete");
  const plot = append(card, "div", "frame-plot");
  const axis = append(plot, "div", "frame-axis");
  axis.setAttribute("aria-hidden", "true");
  for (const value of [max, max / 2, 0]) append(axis, "span", "", num(value));
  const grid = append(plot, "div", "frame-chart");
  grid.style.setProperty("--frame-count", items.length);
  const readout = append(card, "p", "frame-readout");
  readout.setAttribute("aria-live", "polite");
  const detail = append(card, "details", "frame-table");
  append(detail, "summary", "", "Frame data");
  const scroll = append(detail, "div", "table-scroll");
  scroll.tabIndex = 0;
  const table = append(scroll, "table");
  table.setAttribute("aria-label", group.label ?? "Frame measurements");
  const fields = frameColumns.filter(([key]) => items.some((item) => item[key] != null));
  const headerRow = append(append(table, "thead"), "tr");
  for (const [key, text] of fields) {
    append(headerRow, "th", key === "frame" ? "" : "num", text).scope = "col";
  }
  const tbody = append(table, "tbody");
  const members = new Map();
  function select(item) {
    for (const [key, [control, row]] of members) {
      control.setAttribute("aria-pressed", String(key === item));
      row.classList.toggle("is-selected", key === item);
    }
    const summary = ["Frame " + item.frame, num(item.ms) + " ms interval"];
    if (item.partial) summary.push("partial interval");
    const points = [["draws", "draws"], ["glTrips", "GL trips"], ["glMs", "ms GL"], ["drawMs", "ms draw"], ["readbackMs", "ms readback"], ["panelMs", "ms until panel"]];
    for (const [key, title] of points) {
      if (item[key] != null) summary.push(num(item[key]) + " " + title);
    }
    readout.textContent = summary.join(" · ");
  }
  for (const item of items) {
    const barButton = button("frame-point" + (item.partial ? " is-partial" : ""), null, () => select(item));
    barButton.title = "Frame " + item.frame + " · " + num(item.ms) + " ms" + (item.partial ? " partial" : "");
    barButton.setAttribute("aria-label", barButton.title);
    const bar = append(append(barButton, "span", "frame-track"), "span", "frame-bar");
    bar.style.height = Math.max(0, Number(item.ms) || 0) / max * 100 + "%";
    append(barButton, "span", "frame-number", item.frame);
    grid.append(barButton);
    const row = append(tbody, "tr");
    for (const [key] of fields) {
      const value = key === "frame" && item.partial ? item.frame + " (partial)" : num(item[key]);
      append(row, "td", key === "frame" ? "" : "num", value);
    }
    members.set(item, [barButton, row]);
  }
  select(complete[0] ?? items[0]);
  if (items.some((item) => item.partial)) {
    append(card, "p", "frame-key subtle", "Striped bars mark partial intervals excluded from the mean and FPS.");
  }
  if (group.note) append(card, "p", "frame-key subtle", group.note);
  citations(card, group.evidence);
}

function renderFrames() {
  const root = byId("frames");
  const frames = data.frames;
  if (!frames?.items?.length && !frames?.groups?.length) {
    root.hidden = true;
    return;
  }
  header(root, frames.title ?? "Frame pacing", frames.description, "Frames");
  const groups = [frames, ...(frames.groups ?? [])].filter((group) => group.items?.length);
  const lengths = groups.flatMap((group) => group.items.map((row) => Number(row.ms) || 0));
  const longest = Math.max(1, ...lengths);
  const step = Math.pow(10, Math.floor(Math.log10(longest)));
  const max = Math.ceil(longest / step) * step;
  captureCards(root, groups, "Frame captures", (card, group) => frameGrid(card, group, max));
}

function layerRows(layer) {
  if (layer?.rows?.length) return layer.rows;
  if (typeof layer?.text === "string" && layer.text.length) {
    return layer.text.split(/\r?\n/).map((text) => ({ text }));
  }
  return [];
}

function layerStatus(layer) {
  if (layer?.status) return layer.status;
  return layerRows(layer).length ? "captured" : "missing";
}

function startingLayer(loop) {
  if (layerNames.has(loop.defaultLayer)) return loop.defaultLayer;
  return visibleLayers.find(([key]) =>
    ["captured", "measured", "static"].includes(layerStatus(loop.layers?.[key])) || layerRows(loop.layers?.[key]).length
  )?.[0] ?? "x86";
}

function renderExplorer() {
  const root = byId("loops");
  const loops = (data.loops ?? []).slice().sort((a, b) => (b.samples ?? b.share ?? -1) - (a.samples ?? a.share ?? -1));
  if (!loops.length) {
    if (!data.loopDescription) {
      root.hidden = true;
      return null;
    }
    header(root, data.loopTitle ?? "Hot x86 loops", data.loopDescription, "x86 explorer");
    return null;
  }
  header(root, data.loopTitle ?? "Hot x86 loops", data.loopDescription, "x86 explorer");

  const groups = new Map((data.loopGroups ?? []).map((group) => [String(group.id), group]));
  const separated = groups.size > 0;
  const ungrouped = Symbol("ungrouped");
  if (!separated || loops.some((loop) => !groups.has(String(loop.group)))) {
    groups.set(ungrouped, { label: separated ? "Other hotspots" : "Hotspots", unit: "samples" });
  }
  const groupFor = (loop) => groups.has(String(loop.group)) ? String(loop.group) : ungrouped;
  const loopsByGroup = new Map([...groups.keys()].map((key) => [key, loops.filter((loop) => groupFor(loop) === key)]));
  let activeGroup = [...loopsByGroup].find(([, items]) => items.length)[0];
  const groupControls = new Map();
  let groupDescription;
  if (separated) {
    const groupPanel = append(root, "div", "card cohort-panel");
    const groupButtons = append(groupPanel, "div", "cohort-buttons");
    groupButtons.setAttribute("role", "group");
    groupButtons.setAttribute("aria-label", "Measurement cohorts");
    for (const [key, group] of groups) {
      const control = button("cohort-button", group.label, () => {
        changeGroup(key);
        if (loopsByGroup.get(key).length) selectLoop(loopsByGroup.get(key)[0]);
      });
      control.disabled = !loopsByGroup.get(key).length;
      groupButtons.append(control);
      groupControls.set(key, control);
    }
    groupDescription = append(groupPanel, "p", "cohort-description");
    groupDescription.setAttribute("aria-live", "polite");
  }
  const layout = append(root, "div", "trace-layout");
  const index = append(layout, "div", "card loop-index");
  const filters = append(index, "div", "loop-filter");
  const search = append(filters, "input");
  search.type = "search";
  search.placeholder = "Find a loop or address";
  search.setAttribute("aria-label", "Search loops");
  const tiers = [...new Set(loops.map((loop) => loop.tier).filter(Boolean))];
  let tierFilter = null;
  let tierControl = null;
  if (tiers.length) {
    tierControl = append(filters, "div", "filter-control");
    append(tierControl, "label", "", "Tier").htmlFor = "tier-filter";
    tierFilter = append(tierControl, "select");
    tierFilter.id = "tier-filter";
    tierFilter.addEventListener("change", renderIndex);
  }
  const count = append(filters, "p", "loop-count");
  count.setAttribute("aria-live", "polite");
  const list = append(index, "div", "loop-list");
  list.setAttribute("aria-label", "Ranked hotspots");
  const detail = append(layout, "article", "card trace");
  detail.id = "trace-detail";
  const intro = append(detail, "header", "trace-intro");
  const tabs = append(detail, "div", "tablist");
  tabs.style.setProperty("--tab-count", visibleLayers.length);
  tabs.setAttribute("role", "tablist");
  tabs.setAttribute("aria-label", "Translation layers");
  const body = append(detail, "div", "trace-body");
  body.id = "translation-layer";
  body.setAttribute("role", "tabpanel");
  body.tabIndex = 0;
  let active = loopsByGroup.get(activeGroup)[0];
  const loopById = new Map(loops.map((loop) => [String(loop.id), loop]));
  let crossSource = null;
  let layerKey = startingLayer(active);
  let contextLayer = null;
  let origin = null;
  let target = null;
  let lineRefs = new Map();
  let indexControls = [];
  let tabControls = new Map();
  const windowStarts = new Map();
  const windowControls = new Map();
  const longLayerLimit = 150;
  const pageSize = 60;

  function changeGroup(key, clearQuery = true) {
    activeGroup = key;
    for (const [groupKey, control] of groupControls) control.setAttribute("aria-pressed", String(key === groupKey));
    const group = groups.get(key);
    if (groupDescription) {
      groupDescription.textContent = group.description ?? "";
      groupDescription.hidden = !group.description;
    }
    if (clearQuery) search.value = "";
    if (tierFilter) {
      const cohortTiers = [...new Set(loopsByGroup.get(key).map((loop) => loop.tier).filter(Boolean))];
      tierControl.hidden = cohortTiers.length < 2;
      tierFilter.replaceChildren();
      append(tierFilter, "option", "", "All tiers").value = "";
      for (const tier of cohortTiers) append(tierFilter, "option", "", tier).value = tier;
    }
    renderIndex();
    list.scrollTop = 0;
  }

  function renderIndex() {
    list.replaceChildren();
    indexControls = [];
    const needle = search.value.trim().toLocaleLowerCase();
    const cohort = loopsByGroup.get(activeGroup);
    for (const [index, loop] of cohort.entries()) {
      if (tierFilter?.value && loop.tier !== tierFilter.value) continue;
      if (needle && ![loop.label, loop.address, loop.module, loop.tier, loop.observed, loop.summary,
        loop.layers?.pseudo?.summary, ...layerRows(loop.layers?.pseudo).map((line) => line.text)]
        .filter(Boolean).join(" ").toLocaleLowerCase().includes(needle)) continue;
      const select = button("loop-button", null, () => selectLoop(loop));
      select.setAttribute("aria-pressed", String(loop === active));
      select.setAttribute("aria-controls", detail.id);
      append(select, "span", "rank", String(index + 1).padStart(2, "0"));
      const description = append(select, "span");
      append(description, "span", "loop-button-title", loop.label);
      const loopDetails = [loop.address, loop.module].filter(Boolean).join(" · ");
      if (loopDetails) append(description, "span", "loop-button-detail", loopDetails);
      if (loop.samples != null || loop.share != null) {
        const unit = loop.unit ?? groups.get(activeGroup).unit ?? "samples";
        const value = append(select, "span", "loop-button-value", loop.samples != null ? num(loop.samples) + " " + unit : pct(loop.share));
        if (loop.samples != null && loop.share != null) append(value, "small", "", pct(loop.share));
      }
      list.append(select);
      indexControls.push([loop, select]);
    }
    count.textContent = indexControls.length + " of " + cohort.length + " hotspots";
    if (!indexControls.length) append(list, "p", "loop-empty", "No hotspots match these filters.");
  }

  function persist() {
    const selected = target?.key === layerKey ? target : origin?.key === layerKey ? origin : null;
    const route = [active.id, layerKey, selected?.id].filter((item) => item != null)
      .map((item) => encodeURIComponent(String(item))).join("/");
    history.replaceState(null, "", "#trace/" + route);
  }

  function selectLoop(loop, persistSelection = true) {
    if (groupFor(loop) !== activeGroup) changeGroup(groupFor(loop));
    active = loop;
    layerKey = startingLayer(active);
    contextLayer = null;
    origin = null;
    target = null;
    windowStarts.clear();
    for (const [key, control] of indexControls) control.setAttribute("aria-pressed", String(key === active));
    const selected = indexControls.find(([key]) => key === active)?.[1];
    if (selected) {
      const visible = list.getBoundingClientRect();
      const bounds = selected.getBoundingClientRect();
      if (bounds.top < visible.top) list.scrollTop -= visible.top - bounds.top;
      else if (bounds.bottom > visible.bottom) list.scrollTop += bounds.bottom - visible.bottom;
    }
    renderDetail();
    if (persistSelection) persist();
  }

  function selectLayer(key, focus = false) {
    layerKey = key;
    contextLayer = null;
    origin = null;
    target = null;
    renderDetail();
    if (focus) tabControls.get(key)?.focus();
    persist();
  }

  function rowKey(layer, id) {
    return layer + "|" + String(id);
  }

  function findRow(layer, id, loop = active) {
    return layerRows(loop.layers?.[layer]).find((row, index) => String(row.id ?? (index + 1)) === String(id));
  }

  function resolveLink(link) {
    if (!layerNames.has(link.layer)) return null;
    const loop = link.loop == null ? active : loopById.get(String(link.loop));
    return loop && findRow(link.layer, link.id, loop) ? loop : null;
  }

  function selectRow(key, id, focus = false) {
    const current = findRow(key, id);
    if (!current) return;
    const refs = (current.links ?? []).filter((link) => resolveLink(link) === active);
    layerKey = key;
    const related = refs.find((link) => link.layer !== key);
    origin = { key, id };
    contextLayer = related?.layer ?? null;
    target = related ? { key: related.layer, id: related.id } : null;
    windowStarts.delete(key);
    if (related) windowStarts.delete(related.layer);
    renderDetail();
    bringRow(target, false);
    if (focus) bringRow(origin, true);
    persist();
  }

  function followLink(sourceLayer, sourceId, link) {
    const destination = resolveLink(link);
    if (!destination) return;
    if (destination !== active) {
      const toHash = (loop, key, row) => "#trace/" + [loop.id, key, row].map((part) => encodeURIComponent(String(part))).join("/");
      const sourceHash = toHash(active, sourceLayer, sourceId);
      crossSource = { destination, source: active, hash: sourceHash };
      history.replaceState(null, "", sourceHash);
      location.hash = toHash(destination, link.layer, link.id);
      return;
    }
    layerKey = link.layer;
    contextLayer = sourceLayer === link.layer ? null : sourceLayer;
    origin = { key: sourceLayer, id: sourceId };
    target = { key: link.layer, id: link.id };
    windowStarts.delete(link.layer);
    renderDetail();
    bringRow(origin, false);
    bringRow(target, true);
    if (matchMedia("(max-width: 580px)").matches) tabs.scrollIntoView();
    persist();
  }

  function bringRow(row, focus) {
    if (!row) return;
    const entry = lineRefs.get(rowKey(row.key, row.id));
    if (!entry) return;
    const container = entry.line.closest(".code-list");
    const lineBox = entry.line.getBoundingClientRect();
    const containerBox = container.getBoundingClientRect();
    if (lineBox.top < containerBox.top || lineBox.bottom > containerBox.bottom) {
      container.scrollTop += lineBox.top - containerBox.top - container.clientHeight / 3;
    }
    if (focus) entry.control.focus({ preventScroll: true });
  }

  function setWindow(key, start, focusKey) {
    windowStarts.set(key, start);
    renderDetail();
    const window = windowControls.get(key);
    const focus = window?.[focusKey];
    (focus?.disabled ? window?.lineNumber : focus)?.focus();
  }

  function renderPane(panes, key) {
    const layer = active.layers?.[key];
    const status = layerStatus(layer);
    const pane = append(panes, "div", "code-pane");
    pane.dataset.layer = key;
    const head = append(pane, "header", "code-pane-head");
    append(head, "h4", "", layer?.title ?? layerNames.get(key));
    append(head, "span", "status", statuses[status] ?? status).dataset.status = status;
    if (layer?.summary) append(pane, "p", "code-summary", layer.summary);
    citations(pane, layer?.evidence);
    const rows = layerRows(layer);
    if (!rows.length) {
      append(pane, "p", "trace-empty", layer?.empty ?? "No code rows are available for this layer.");
      return;
    }
    const selected = target?.key === key ? target : origin?.key === key ? origin : null;
    const selectedIndex = selected ? rows.findIndex((row, index) => String(row.id ?? (index + 1)) === String(selected.id)) : -1;
    const long = rows.length > longLayerLimit;
    const first = long ? Math.max(0, Math.min(rows.length - pageSize, windowStarts.get(key) ?? selectedIndex - 14)) : 0;
    const end = long ? Math.min(rows.length, first + pageSize) : rows.length;
    if (long) {
      const tools = append(pane, "div", "code-navigation");
      append(tools, "span", "subtle mono", "Lines " + num(first + 1) + "–" + num(end) + " of " + num(rows.length));
      const pages = append(tools, "div", "code-page-buttons");
      const earlier = button("text-button", "Earlier", () => setWindow(key, Math.max(0, first - pageSize), "earlier"));
      earlier.disabled = first === 0;
      const later = button("text-button", "Later", () => setWindow(key, Math.min(rows.length - pageSize, first + pageSize), "later"));
      later.disabled = end === rows.length;
      pages.append(earlier, later);
      const form = append(tools, "form", "code-jump");
      const lineNumber = append(form, "input");
      lineNumber.type = "number";
      lineNumber.min = "1";
      lineNumber.max = String(rows.length);
      lineNumber.placeholder = "Line #";
      lineNumber.required = true;
      lineNumber.setAttribute("aria-label", "Go to line in " + (layer?.title ?? layerNames.get(key)));
      const jump = append(form, "button", "text-button", "Go");
      jump.type = "submit";
      form.addEventListener("submit", (event) => {
        event.preventDefault();
        const index = Number(lineNumber.value) - 1;
        if (!rows[index]) return;
        if (key !== layerKey) [layerKey, contextLayer] = [key, layerKey];
        windowStarts.delete(key);
        target = { key, id: rows[index].id ?? (index + 1) };
        origin = null;
        renderDetail();
        bringRow(target, true);
        persist();
      });
      windowControls.set(key, { earlier, later, lineNumber });
    }
    const codeList = append(pane, "ol", "code-list");
    codeList.start = first + 1;
    codeList.setAttribute("aria-label", (layer?.title ?? layerNames.get(key)) + " code");
    const controls = new Map();
    for (let index = first; index < end; index++) {
      const row = rows[index];
      const id = row.id ?? (index + 1);
      const identity = rowKey(key, id);
      const line = append(codeList, "li", "code-line");
      const isOrigin = origin && rowKey(origin.key, origin.id) === identity;
      const isTarget = target && rowKey(target.key, target.id) === identity;
      line.classList.toggle("is-source", !!isOrigin);
      line.classList.toggle("is-target", !!isTarget);
      append(line, "span", "code-number", index + 1).setAttribute("aria-hidden", "true");
      const content = append(line, "div", "code-content");
      const control = button("code-select", null, () => selectRow(key, id, true));
      control.setAttribute("aria-pressed", String(!!(isOrigin || isTarget)));
      const tabbable = selectedIndex >= first && selectedIndex < end ? selectedIndex : first;
      control.tabIndex = index === tabbable ? 0 : -1;
      control.addEventListener("keydown", (event) => {
        const next = { ArrowUp: index - 1, ArrowDown: index + 1, Home: first, End: end - 1 }[event.key];
        if (!controls.has(next)) return;
        event.preventDefault();
        const nextControl = controls.get(next);
        for (const lineControl of controls.values()) lineControl.tabIndex = lineControl === nextControl ? 0 : -1;
        nextControl.focus();
      });
      if (row.address) append(control, "span", "code-address", row.address);
      const instruction = String(row.text ?? "");
      const longInstruction = instruction.length > 360;
      append(control, "code", "code-text", longInstruction ? instruction.slice(0, 340) + " …" : instruction || " ");
      if (!row.text && !row.address) control.setAttribute("aria-label", "Blank code line " + (index + 1));
      content.append(control);
      controls.set(index, control);
      if (longInstruction) {
        const expanded = append(content, "details", "code-full-line");
        append(expanded, "summary", "", "Full instruction · " + num(instruction.length) + " characters");
        const pre = append(expanded, "pre", "", instruction);
        pre.tabIndex = 0;
      }
      if (row.note) append(content, "p", "code-note", row.note);
      if (row.links?.length) {
        line.classList.add("is-linked");
        const refs = append(content, "div", "line-links");
        for (const link of row.links) {
          const control = button("row-link", (layerNames.get(link.layer) ?? link.layer) + " ↗" +
            (link.label ? " " + link.label : ""), () => followLink(key, id, link));
          control.disabled = !resolveLink(link);
          if (control.disabled) control.title = "Linked row is unavailable";
          refs.append(control);
        }
      }
      lineRefs.set(identity, { line, control });
    }
  }

  function renderDetail() {
    intro.replaceChildren();
    tabs.replaceChildren();
    body.replaceChildren();
    lineRefs = new Map();
    tabControls = new Map();
    windowControls.clear();
    const meta = [active.address, active.module, active.tier, active.observed].filter(Boolean).join(" · ");
    if (meta) append(intro, "p", "trace-meta", meta);
    append(intro, "h3", "", active.label);
    if (active.summary) append(intro, "p", "trace-summary", active.summary);
    citations(intro, active.evidence);
    if (active.related?.length || crossSource?.destination === active) {
      const related = append(intro, "div", "trace-related");
      if (crossSource?.destination === active) {
        anchor(related, "Return to " + crossSource.source.label, crossSource.hash);
      }
      for (const link of active.related ?? []) {
        const destination = loopById.get(String(link.id));
        if (destination) {
          anchor(related, link.label ?? destination.label,
            "#trace/" + encodeURIComponent(destination.id) + "/" + startingLayer(destination));
        }
      }
    }
    for (const [index, [key, name]] of visibleLayers.entries()) {
      const status = layerStatus(active.layers?.[key]);
      const control = button("layer-tab", null, () => selectLayer(key, true));
      control.id = "layer-" + key;
      control.setAttribute("role", "tab");
      control.setAttribute("aria-controls", body.id);
      control.setAttribute("aria-selected", String(layerKey === key));
      control.tabIndex = key === layerKey ? 0 : -1;
      control.addEventListener("keydown", (event) => {
        const length = visibleLayers.length;
        const directions = { ArrowLeft: (index + length - 1) % length, ArrowRight: (index + 1) % length, Home: 0, End: length - 1 };
        if (!(event.key in directions)) return;
        event.preventDefault();
        selectLayer(visibleLayers[directions[event.key]][0], true);
      });
      append(control, "span", "tab-label", name);
      append(control, "span", "tab-status", statuses[status] ?? status);
      tabControls.set(key, control);
      tabs.append(control);
    }
    body.setAttribute("aria-labelledby", "layer-" + layerKey);
    const toolbar = append(body, "div", "trace-toolbar");
    const address = target?.key === layerKey ? findRow(layerKey, target.id)?.address : null;
    const guide = contextLayer ? (layerNames.get(layerKey) + " ↔ " + layerNames.get(contextLayer)) :
      address ? "Focused instruction · " + address : "Select a code line or follow a source link.";
    append(toolbar, "span", "subtle", guide);
    if (contextLayer) {
      const toggle = button("context-button", "Close related layer", () => {
        contextLayer = null;
        renderDetail();
        bringRow(target?.key === layerKey ? target : origin, true);
      });
      toolbar.append(toggle);
    }
    const panes = append(body, "div", contextLayer ? "trace-panes split" : "trace-panes");
    renderPane(panes, layerKey);
    if (contextLayer && contextLayer !== layerKey) renderPane(panes, contextLayer);
  }

  function restore(parts) {
    const [id, key, row] = parts;
    const loop = loopById.get(id);
    if (!loop) return;
    selectLoop(loop, false);
    if (layerNames.has(key)) {
      layerKey = key;
      if (row != null && findRow(key, row)) target = { key, id: row };
      renderDetail();
      bringRow(target, false);
    }
    const jumpToInstruction = target && matchMedia("(max-width: 580px)").matches;
    (jumpToInstruction ? tabs : root).scrollIntoView();
  }

  search.addEventListener("input", renderIndex);
  changeGroup(activeGroup, false);
  renderDetail();
  return restore;
}

function renderCounters() {
  const root = byId("counters");
  if (!data.counters?.length && !data.counterGroups?.length) {
    root.hidden = true;
    return;
  }
  header(root, data.counterTitle ?? "Runtime counters", data.counterDescription, "Counters");
  function renderGrid(parent, items, subgroup = false) {
    const grid = append(parent, "div", "counter-grid");
    for (const item of items) {
      const counter = append(grid, "article", "card counter");
      append(counter, subgroup ? "h4" : "h3", "", item.label);
      append(counter, "p", "counter-value", num(item.value));
      if (item.detail) append(counter, "p", "counter-detail", item.detail);
    }
  }
  if (data.counters?.length) renderGrid(root, data.counters);
  for (const group of data.counterGroups ?? []) {
    const subsection = append(root, "section", "counter-subgroup");
    append(subsection, "h3", "", group.title);
    if (group.description) append(subsection, "p", "counter-group-info", group.description);
    renderGrid(subsection, group.items ?? [], true);
    citations(subsection, group.evidence);
  }
}

function renderEvidence() {
  const root = byId("evidence");
  if (!evidenceItems.length && !data.notes?.length) {
    root.hidden = true;
    return;
  }
  header(root, "Evidence and methods", data.evidenceDescription, "Evidence");
  if (data.notes?.length) {
    const grid = append(root, "div", "method-grid");
    for (const item of data.notes) {
      const note = append(grid, "article", "card method");
      if (item.title) append(note, "h3", "", item.title);
      append(note, "p", "", item.text ?? item);
    }
  }
  const stack = append(root, "div", "evidence-stack");
  for (const item of evidenceItems) {
    const evidence = append(stack, "details", "card evidence-item");
    evidence.id = "evidence-" + String(item.id);
    const head = append(evidence, "summary", "", item.title);
    if (item.kind) append(head, "span", "kind", item.kind);
    if (item.summary) append(evidence, "p", "", item.summary);
    if (item.image) {
      const figure = append(evidence, "figure");
      const img = append(figure, "img");
      img.loading = "lazy";
      img.src = item.image;
      img.alt = item.alt ?? item.title;
      if (item.caption) append(figure, "figcaption", "", item.caption);
    }
    if (item.table?.columns?.length && item.table.rows?.length) {
      const filter = item.table.rows.length > 20 && append(evidence, "div", "evidence-filter");
      const scroll = append(evidence, "div", "table-scroll evidence-table");
      scroll.tabIndex = 0;
      const table = append(scroll, "table");
      table.setAttribute("aria-label", item.table.label ?? item.title);
      const headings = append(append(table, "thead"), "tr");
      for (const heading of item.table.columns) append(headings, "th", "", heading).scope = "col";
      const contents = append(table, "tbody");
      for (const values of item.table.rows) {
        const row = append(contents, "tr");
        for (const value of values) append(row, "td", typeof value === "number" ? "mono" : "", num(value));
      }
      if (filter) {
        const search = append(filter, "input");
        search.type = "search";
        search.placeholder = "Filter rows";
        search.setAttribute("aria-label", "Filter " + item.title);
        const count = append(filter, "span", "subtle");
        count.setAttribute("role", "status");
        const entries = item.table.rows.map((values, i) => [
          contents.rows[i], values.concat(values.map(num)).join(" ").toLowerCase()
        ]);
        function update() {
          const term = search.value.trim().toLowerCase();
          let shown = 0;
          for (const [row, value] of entries) {
            row.hidden = !value.includes(term);
            if (!row.hidden) shown++;
          }
          count.textContent = num(shown) + " of " + num(entries.length);
          scroll.scrollTop = 0;
        }
        search.addEventListener("input", update);
        update();
      }
    }
    if (item.text) {
      const parent = item.table ? append(evidence, "details", "raw-capture") : evidence;
      if (item.table) append(parent, "summary", "", "Raw capture output");
      const pre = append(parent, "pre", "", item.text);
      pre.tabIndex = 0;
    }
  }
}

renderOverview();
renderTiming();
renderFrames();
const restoreTrace = renderExplorer();
renderCounters();
renderEvidence();

function followHash() {
  const hash = location.hash.slice(1);
  try {
    if (hash.startsWith("trace/")) {
      if (restoreTrace) restoreTrace(hash.slice(6).split("/").map(decodeURIComponent));
    } else if (hash.startsWith("evidence-")) {
      const item = byId(decodeURIComponent(hash));
      if (item) {
        item.open = true;
        item.scrollIntoView();
      }
    }
  } catch (error) {
    if (!(error instanceof URIError)) throw error;
  }
}
addEventListener("hashchange", followHash);
document.addEventListener("click", (event) => {
  if (event.target.closest("a")?.hash === location.hash) followHash();
});
requestAnimationFrame(followHash);
