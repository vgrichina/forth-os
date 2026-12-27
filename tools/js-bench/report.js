#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');

const kernelNames = ['pixels', 'direct', 'rest', 'dispatch', 'properties'];

function identity(result, label) {
  assert.deepEqual(result.results.map(k => k.name), kernelNames, `${label} kernel order`);
  for (const row of result.results) {
    assert(Number.isInteger(row.units) && row.units > 0, `${label} ${row.name} unit count`);
    assert(Number.isInteger(row.repeats) && row.repeats > 0, `${label} ${row.name} batch size`);
    assert(row.medianMs > 0 && row.sampleMs.length === result.samples, `${label} ${row.name} timing`);
    assert(row.sampleMs.every(value => Number.isFinite(value) && value >= 0), `${label} ${row.name} samples`);
    const measured = median(row.sampleMs) / row.repeats;
    assert(Math.abs(measured - row.medianMs) < 1e-8 * measured, `${label} ${row.name} wrong median`);
  }
  return result.results.map(({ name, units, unit, checksum, imageChecksum }) => ({ name, units, unit, checksum, imageChecksum }));
}

function parseCapture(output, label) {
  const reports = [...output.matchAll(/JSBENCH (\{[^\r\n]*\})/g)].map(match => JSON.parse(match[1]));
  assert(reports.length, `${label} produced no JSBENCH result.\n${output.slice(-1000)}`);
  for (const result of reports) identity(result, label);
  return reports;
}

function median(values) {
  const sorted = values.slice().sort((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length & 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

function addPhone(report, files, device, build) {
  const captures = files.flatMap(file => parseCapture(fs.readFileSync(file, 'utf8'), file));
  const expected = identity(report.results[0], 'host reference');
  for (const capture of captures) assert.deepEqual(identity(capture, 'phone'), expected, 'phone mismatched work or checksums');
  return { ...report, phone: { device: device || 'Forth phone browser', build: build || 'build unspecified', files, captures } };
}

function format(report) {
  const { host, engines, results, phone } = report;
  const lines = [
    `Host: ${host.cpu} — ${host.platform} ${host.release}, ${host.arch}`,
    '',
    'Microseconds per invocation, median of round medians [range of round medians]',
    ['engine · execution', 'clock', 'rounds', ...kernelNames].join('\t'),
  ];
  const sources = Object.entries(engines).map(([name, engine]) => [
    `${engine.label} · ${engine.mode}`, results.filter(run => run.engine === name),
  ]);
  if (phone) sources.push([`${phone.device} · physical device (${phone.build})`, phone.captures]);
  for (const [name, rows] of sources) {
    assert(rows.length, `No samples for ${name}`);
    const cells = kernelNames.map((_, i) => {
      const us = rows.map(run => run.results[i].medianMs * 1000);
      return `${median(us).toFixed(2)} [${Math.min(...us).toFixed(2)}–${Math.max(...us).toFixed(2)}]`;
    });
    lines.push([name, [...new Set(rows.map(run => run.clock))].join('/'), rows.length, ...cells].join('\t'));
  }
  if (phone) {
    const settings = phone.captures.map(({ samples, minMs, clock }) => `${samples}×${minMs} ms target, ${clock}`);
    lines.push('', `Phone captures — ${phone.files.join(', ')} (${settings.join(' / ')})`);
  }
  return lines.join('\n');
}

function compare(left, right) {
  const first = left[0];
  const expected = identity(first, 'reference');
  const settings = ({ clock, samples, minMs }) => ({ clock, samples, minMs });
  for (const row of [...left, ...right]) {
    assert.deepEqual(identity(row, 'capture'), expected, 'different work or checksums');
    assert.deepEqual(settings(row), settings(first), 'different measurement settings');
  }
  const lines = [
    `A and B have ${left.length} and ${right.length} rounds of ${first.samples} batches, ${first.minMs} ms target, ${first.clock}`,
    'Median of round medians. B/A above 1 means A ran faster.',
    ['workload', 'work', 'A (ms)', 'B (ms)', 'A (ns/unit)', 'B (ns/unit)', 'B/A'].join('\t'),
  ];
  for (const [i, { name, units, unit }] of expected.entries()) {
    const [a, b] = [left, right].map(group => median(group.map(run => run.results[i].medianMs)));
    lines.push([name, units + ' ' + unit, a.toFixed(3), b.toFixed(3),
      (a * 1e6 / units).toFixed(2), (b * 1e6 / units).toFixed(2), (b / a).toFixed(2)].join('\t'));
  }
  return lines.join('\n');
}

module.exports = { identity, parseCapture, addPhone, format, compare, median };
if (require.main === module) {
  try {
    const [hostFile, ...phoneFiles] = process.argv.slice(2);
    if (hostFile === '--compare') {
      const split = phoneFiles.indexOf('--');
      assert(split > 0 && split < phoneFiles.length - 1,
        'Usage: node tools/js-bench/report.js --compare a.log [...] -- b.log [...]');
      const read = files => files.flatMap(f => parseCapture(fs.readFileSync(f, 'utf8'), f));
      console.log(compare(read(phoneFiles.slice(0, split)), read(phoneFiles.slice(split + 1))));
      return;
    }
    if (!phoneFiles.length && process.env.JS_PHONE_CAPTURE) phoneFiles.push(process.env.JS_PHONE_CAPTURE);
    assert(hostFile, 'Usage: node tools/js-bench/report.js build/js-bench/run-…/results.json [phone.log …]');
    const host = JSON.parse(fs.readFileSync(hostFile, 'utf8'));
    console.log(format(phoneFiles.length ? addPhone(host, phoneFiles, process.env.JS_PHONE_DEVICE, process.env.JS_PHONE_BUILD) : host));
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}
