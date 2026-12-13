--!strict
-- The HTML report (index.html in the report folder): one self-contained page with the data in it,
-- so it opens straight from disk, works offline and can be passed around as one file. A small
-- script draws three views from the data: the tests, with each test's error, screen, steps,
-- trace and logs; the coverage, with each file's source; and insights from the run history:
-- the trend, the flakiest tests and the slowest.

local serde = require("@lune/serde")
local document = require("./document")
local history = require("./history")
local icon = require("../util/icon")

local page = {}

export type Runs = { [string]: document.Document }

-- What the page needs of a document's coverage: the totals and, per file, the source with each
-- statement line's count, the functions and the `if` arms.
local function coverageView(doc: document.Document): any
	local result = document.summary(doc)
	local coverage = doc.coverage
	if not result or not coverage then
		return nil
	end
	local files = {}
	for _, file in result.files do
		local counts = {}
		for _, line in file.lines do
			table.insert(counts, { line, file.hits[line] or 0 })
		end
		table.insert(files, {
			file = file.file,
			percent = file.percent,
			covered = file.covered,
			total = file.total,
			functions = file.functions,
			functionsCovered = file.functionsCovered,
			branches = file.branches,
			branchesCovered = file.branchesCovered,
			counts = counts,
			source = coverage.sources[file.file] or "",
		})
	end
	return {
		percent = result.percent,
		covered = result.covered,
		total = result.total,
		functionsCovered = result.functionsCovered,
		functionsTotal = result.functionsTotal,
		branchesCovered = result.branchesCovered,
		branchesTotal = result.branchesTotal,
		threshold = coverage.threshold,
		files = files,
	}
end

-- The page for the latest run of each kind, with their history. `project` names the page.
function page.html(project: string, runs: Runs, past: history.History): string
	local model = { project = project, runs = {}, history = {} }
	for kind, doc in runs do
		model.runs[kind] = {
			kind = doc.kind,
			startedAt = doc.startedAt,
			seconds = doc.seconds,
			shards = doc.shards,
			results = doc.results,
			coverage = coverageView(doc),
		}
		model.history[kind] = past[kind] or {}
	end
	-- "<" never reaches the page raw, so no text in the data can close the script tag.
	local data = string.gsub(serde.encode("json", model), "<", "\\u003c")
	return table.concat({
		"<!DOCTYPE html>",
		'<html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		icon.link,
		"<title>Playthrough report</title>",
		`<style>{page.STYLE}</style></head><body>`,
		'<div id="app"><p class="loading">Loading the report…</p></div>',
		'<div id="tip" role="tooltip" hidden></div>',
		`<script id="playthrough-data" type="application/json">{data}</script>`,
		`<script>{page.SCRIPT}</script>`,
		"</body></html>",
	}, "\n")
end

page.STYLE = [==[
:root { color-scheme: light dark;
  --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de; --panel: #f6f8fa; --accent: #0969da;
  --good-text: #1a7f37; --flaky-text: #9a6700; --bad-text: #cf222e; --skip-text: #656d76;
  --good: #0aac23; --flaky: #fbb315; --bad: #dc3c3d; --skip: #b1b8c0; --series: #257de0;
  --hit: #dafbe1; --miss: #ffebe9; --badbg: #ffebe9; --surface: #ffffff; }
@media (prefers-color-scheme: dark) { :root {
  --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d; --panel: #161b22; --accent: #4493f8;
  --good-text: #3fb950; --flaky-text: #d29922; --bad-text: #f85149; --skip-text: #8d96a0;
  --skip: #59636e; --series: #338ced; --hit: #12261e; --miss: #2d1214; --badbg: #2d1214; --surface: #0d1117; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--fg); font: 14px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
a { color: var(--accent); text-decoration: none; } a:hover { text-decoration: underline; }
:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
code, pre, .mono { font: 12px/1.5 ui-monospace, SFMono-Regular, Consolas, monospace; }
header { padding: 20px 32px 0; border-bottom: 1px solid var(--line); background: var(--panel); }
header .top { display: flex; flex-wrap: wrap; align-items: center; gap: 12px 24px; }
h1 { margin: 0; font-size: 20px; } h1 .logo { width: 36px; height: 36px; vertical-align: -10px; margin-right: 10px; border-radius: 8px; } h2 { font-size: 18px; margin: 16px 0 6px; } h3 { font-size: 15px; margin: 28px 0 8px; }
.muted { color: var(--muted); } .meta { margin: 4px 0 0; }
nav.kinds, nav.views { display: flex; gap: 4px; }
nav.kinds a { padding: 3px 12px; border: 1px solid var(--line); border-radius: 999px; color: var(--fg); }
nav.kinds a[aria-current] { background: var(--fg); color: var(--bg); border-color: var(--fg); }
nav.views { margin-top: 12px; }
nav.views a { padding: 8px 14px; color: var(--muted); border-bottom: 2px solid transparent; }
nav.views a[aria-current] { color: var(--fg); border-bottom-color: var(--accent); font-weight: 600; }
main { padding: 20px 32px 48px; max-width: 1280px; }
.bar-row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin: 0 0 16px; }
.chip { display: inline-flex; gap: 6px; align-items: center; padding: 4px 12px; border: 1px solid var(--line); border-radius: 999px; color: var(--fg); }
.chip[aria-current] { border-color: var(--accent); box-shadow: inset 0 0 0 1px var(--accent); }
.chip.passed { color: var(--good-text); } .chip.failed { color: var(--bad-text); } .chip.flaky { color: var(--flaky-text); } .chip.skipped { color: var(--skip-text); }
input[type=search] { padding: 6px 10px; min-width: 280px; flex: 1; max-width: 420px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); }
details.file { border: 1px solid var(--line); border-radius: 8px; margin: 0 0 12px; overflow: hidden; }
details.file > summary { cursor: pointer; padding: 8px 12px; background: var(--panel); display: flex; gap: 12px; align-items: baseline; flex-wrap: wrap; }
details.file > summary .name { font-weight: 600; flex: 1; }
a.test { display: flex; gap: 10px; align-items: baseline; padding: 6px 12px 6px 16px; border-top: 1px solid var(--line); color: var(--fg); }
a.test:hover { background: var(--panel); text-decoration: none; }
a.test .name { flex: 1; } a.test .why { display: block; color: var(--bad-text); font-size: 12px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 900px; }
.icon { display: inline-block; width: 1.2em; text-align: center; font-weight: 700; }
.icon.passed, .status.passed { color: var(--good-text); } .icon.failed, .status.failed { color: var(--bad-text); }
.icon.flaky, .status.flaky { color: var(--flaky-text); } .icon.skipped, .status.skipped { color: var(--skip-text); }
.status { font-weight: 600; }
.pill { font-size: 12px; padding: 0 8px; border-radius: 999px; border: 1px solid currentColor; }
.pill.flaky { color: var(--flaky-text); } .pill.failed { color: var(--bad-text); }
.time, .num { color: var(--muted); font-variant-numeric: tabular-nums; white-space: nowrap; }
pre { margin: 0; padding: 10px 12px; overflow-x: auto; background: var(--panel); border-radius: 6px; }
pre.error { background: var(--badbg); white-space: pre-wrap; }
.cards { display: flex; flex-wrap: wrap; gap: 12px; margin: 8px 0 20px; }
.card { border: 1px solid var(--line); border-radius: 8px; padding: 10px 16px; min-width: 150px; }
.card .value { font-size: 26px; font-weight: 600; } .card .label { color: var(--muted); font-size: 12px; }
.good { color: var(--good-text); } .fair { color: var(--flaky-text); } .poor { color: var(--bad-text); }
table.list { border-collapse: collapse; width: 100%; margin: 4px 0 8px; }
table.list th, table.list td { text-align: left; padding: 6px 10px; border-bottom: 1px solid var(--line); vertical-align: top; }
table.list th { font-weight: 600; color: var(--muted); font-size: 12px; }
table.list td.num, table.list th.num { text-align: right; }
.meter { width: 140px; height: 8px; border-radius: 4px; background: var(--miss); overflow: hidden; }
.meter > span { display: block; height: 100%; background: currentColor; border-radius: 4px; }
table.steps { border-collapse: collapse; width: 100%; } table.steps td { padding: 3px 8px; }
table.steps td.barcell { width: 50%; } .hbar { display: block; height: 10px; background: var(--series); border-radius: 0 4px 4px 0; min-width: 2px; }
ul.logs { list-style: none; padding: 0; margin: 0; } ul.logs li { padding: 4px 0; border-bottom: 1px solid var(--line); }
ul.logs li.error code { color: var(--bad-text); } ul.logs li.warning code { color: var(--flaky-text); }
.strip { display: flex; flex-wrap: wrap; gap: 3px; }
.strip .cell { width: 20px; height: 20px; border-radius: 4px; display: inline-flex; align-items: center; justify-content: center; font-size: 11px; font-weight: 700; color: #fff; }
.cell.passed { background: var(--good); } .cell.failed { background: var(--bad); } .cell.flaky { background: var(--flaky); color: #1f2328; } .cell.skipped { background: var(--skip); }
.trace { display: grid; grid-template-columns: minmax(260px, 2fr) 3fr; gap: 12px; }
@media (max-width: 900px) { .trace { grid-template-columns: 1fr; } }
ol.commands { list-style: none; margin: 0; padding: 0; max-height: 560px; overflow-y: auto; border: 1px solid var(--line); border-radius: 6px; }
ol.commands button { all: unset; box-sizing: border-box; display: block; width: 100%; padding: 4px 8px; cursor: pointer; font: 12px/1.5 ui-monospace, SFMono-Regular, Consolas, monospace; border-bottom: 1px solid var(--line); }
ol.commands button:hover { background: var(--panel); }
ol.commands button[aria-current] { background: var(--panel); box-shadow: inset 3px 0 0 var(--accent); }
ol.commands button:focus-visible { outline: 2px solid var(--accent); outline-offset: -2px; }
.controls { display: flex; gap: 8px; align-items: center; margin: 0 0 8px; }
button.small { padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); cursor: pointer; font: inherit; }
.chart { width: 100%; max-width: 860px; height: auto; display: block; }
.chart text { fill: var(--muted); font-size: 11px; font-family: system-ui, sans-serif; }
.chart .grid { stroke: var(--line); stroke-width: 1; }
.chart .hit { fill: transparent; cursor: default; } .chart .hit:hover, .chart .hit:focus { fill: var(--fg); fill-opacity: 0.06; outline: none; }
.legend { display: flex; flex-wrap: wrap; gap: 16px; margin: 4px 0 8px; font-size: 12px; }
.legend span::before { content: ""; display: inline-block; width: 10px; height: 10px; border-radius: 2px; margin-right: 6px; vertical-align: -1px; background: var(--swatch); }
#tip { position: fixed; z-index: 10; pointer-events: none; background: var(--fg); color: var(--bg); padding: 6px 10px; border-radius: 6px; font-size: 12px; white-space: pre; box-shadow: 0 4px 12px rgba(0,0,0,.2); }
table.code { border-collapse: collapse; width: 100%; tab-size: 4; }
table.code td { padding: 0 10px; white-space: pre; vertical-align: top; font: 12px/1.6 ui-monospace, SFMono-Regular, Consolas, monospace; }
table.code td.n, table.code td.c { color: var(--muted); text-align: right; user-select: none; width: 1%; }
table.code td.b { width: 1%; white-space: nowrap; }
tr.hit { background: var(--hit); } tr.miss { background: var(--miss); }
.arm { font-size: 11px; padding: 0 6px; border-radius: 999px; border: 1px solid var(--bad-text); color: var(--bad-text); }
.empty { padding: 24px; text-align: center; color: var(--muted); border: 1px dashed var(--line); border-radius: 8px; }
.back { display: inline-block; margin: 0 0 4px; }
]==]

page.SCRIPT = [==[
(function () {
"use strict";
var DATA = JSON.parse(document.getElementById("playthrough-data").textContent);
var KINDS = Object.keys(DATA.runs).sort();
var LABEL = { "end-to-end": "End-to-end", unit: "Unit" };
var STATUS = {
  passed: { icon: "✓", label: "Passed" },
  failed: { icon: "✗", label: "Failed" },
  flaky: { icon: "↻", label: "Flaky" },
  skipped: { icon: "–", label: "Skipped" }
};
var app = document.getElementById("app");
var tip = document.getElementById("tip");

function esc(value) {
  return String(value == null ? "" : value).replace(/[&<>"']/g, function (c) {
    return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
  });
}
function list(value) { return Array.isArray(value) ? value : []; }
function dur(s) {
  s = s || 0;
  if (s < 1) return Math.round(s * 1000) + "ms";
  if (s < 60) return s.toFixed(1) + "s";
  var m = Math.floor(s / 60), r = Math.round(s - m * 60);
  return m + "m " + (r < 10 ? "0" : "") + r + "s";
}
function when(t) { return new Date(t * 1000).toLocaleString(); }
function day(t) { var d = new Date(t * 1000); return (d.getMonth() + 1) + "/" + d.getDate(); }
// Rounded as the terminal rounds, except that nothing short of everything shows as 100%.
function pct(n) { var r = Math.round(n * 10) / 10; if (r >= 100 && n < 100) r = 99.9; return r.toFixed(1) + "%"; }
function grade(p) { return p >= 90 ? "good" : p >= 60 ? "fair" : "poor"; }
function statusOf(t) { return t.flaky ? "flaky" : t.status; }
function icon(status) {
  var s = STATUS[status];
  return '<span class="icon ' + status + '" role="img" aria-label="' + s.label + '" title="' + s.label + '">' + s.icon + "</span>";
}
function badge(status) {
  var s = STATUS[status];
  return '<span class="status ' + status + '"><span aria-hidden="true">' + s.icon + "</span> " + s.label + "</span>";
}
function section(title, body) { return "<h3>" + esc(title) + "</h3>" + body; }
function firstLine(text) { return String(text || "").split("\n")[0]; }

// The view lives in the address, so each view can be linked to and Back works.
function readState() {
  var p = new URLSearchParams(location.hash.slice(1));
  var kind = p.get("kind");
  if (KINDS.indexOf(kind) < 0) kind = KINDS[0];
  return { kind: kind, view: p.get("view") || "tests", status: p.get("s") || "all", q: p.get("q") || "", test: p.get("test"), file: p.get("file") };
}
function link(changes) {
  var s = Object.assign(readState(), changes);
  var p = new URLSearchParams();
  p.set("kind", s.kind);
  if (s.view !== "tests") p.set("view", s.view);
  if (s.status !== "all") p.set("s", s.status);
  if (s.q) p.set("q", s.q);
  if (s.test) p.set("test", s.test);
  if (s.file) p.set("file", s.file);
  return "#" + p.toString();
}

function totals(run) {
  var t = { all: 0, passed: 0, failed: 0, flaky: 0, skipped: 0, broken: 0 };
  run.results.forEach(function (f) {
    if (f.error) t.broken++;
    list(f.tests).forEach(function (x) { t.all++; t[statusOf(x)]++; });
  });
  return t;
}

function header(state, run) {
  var t = totals(run);
  var kinds = KINDS.length > 1 ? '<nav class="kinds" aria-label="Kind of tests">' + KINDS.map(function (k) {
    return '<a href="' + link({ kind: k, test: null, file: null }) + '"' + (k === state.kind ? ' aria-current="page"' : "") + ">" + esc(LABEL[k] || k) + "</a>";
  }).join("") + "</nav>" : "";
  var views = [["tests", "Tests"]];
  if (run.coverage) views.push(["coverage", "Coverage"]);
  views.push(["insights", "Insights"]);
  var nav = '<nav class="views" aria-label="Views">' + views.map(function (v) {
    // A run with a coverage report opens it: its pages are beside this one.
    var href = v[0] === "coverage" && run.coverageSite ? esc(run.coverageSite) : link({ view: v[0], test: null, file: null });
    return '<a href="' + href + '"' + (state.view === v[0] ? ' aria-current="page"' : "") + ">" + v[1] + "</a>";
  }).join("") + "</nav>";
  var verdict = t.failed + t.broken > 0 ? '<span class="status failed">' + (t.failed + t.broken) + " failed</span>" : '<span class="status passed">All passed</span>';
  var icon = document.querySelector('link[rel="icon"]');
  return "<header><div class=\"top\"><h1>" + (icon ? '<img class="logo" src="' + icon.href + '" alt="">' : "") + esc(DATA.project) + ' <span class="muted">· ' + esc(LABEL[state.kind] || state.kind) + " tests</span></h1>" + kinds + "</div>" +
    '<div class="meta">' + verdict + ' <span class="muted">· ' + esc(when(run.startedAt)) + " · took " + dur(run.seconds) +
    (run.shards > 1 ? " · " + run.shards + " shards merged" : "") + " · " + t.all + " tests in " + run.results.length + " files</span></div>" + nav + "</header>";
}

function search(state, placeholder) {
  return '<input type="search" data-search placeholder="' + placeholder + '" aria-label="' + placeholder + '" value="' + esc(state.q) + '">';
}

function testsView(state, run) {
  var t = totals(run);
  var chips = ["all", "passed", "failed", "flaky", "skipped"].map(function (s) {
    var n = s === "all" ? t.all : t[s] + (s === "failed" ? t.broken : 0);
    var label = s === "all" ? "All" : '<span aria-hidden="true">' + STATUS[s].icon + "</span> " + STATUS[s].label;
    return '<a class="chip ' + s + '" href="' + link({ status: s }) + '"' + (state.status === s ? ' aria-current="true"' : "") + ">" + label + " <b>" + n + "</b></a>";
  }).join("");
  var q = state.q.toLowerCase();
  var matches = function (text) { return !q || text.toLowerCase().indexOf(q) >= 0; };
  var cards = run.results.map(function (f, fi) {
    var tests = list(f.tests).map(function (x, ti) { return { x: x, ti: ti }; }).filter(function (o) {
      return (state.status === "all" || statusOf(o.x) === state.status) && matches(f.file + " " + o.x.name);
    });
    var broken = f.error && (state.status === "all" || state.status === "failed") && matches(f.file);
    if (!tests.length && !broken) return "";
    var counts = {};
    list(f.tests).forEach(function (x) { var s = statusOf(x); counts[s] = (counts[s] || 0) + 1; });
    var summary = ["passed", "flaky", "failed", "skipped"].filter(function (s) { return counts[s]; }).map(function (s) {
      return '<span class="status ' + s + '"><span aria-hidden="true">' + STATUS[s].icon + "</span> " + counts[s] + ' <span class="muted">' + STATUS[s].label.toLowerCase() + "</span></span>";
    }).join(" ");
    var rows = tests.map(function (o) {
      var s = statusOf(o.x);
      return '<a class="test" href="' + link({ test: fi + "." + o.ti }) + '">' + icon(s) + '<span class="name">' + esc(o.x.name) +
        (o.x.status === "failed" && o.x.error ? '<span class="why">' + esc(firstLine(o.x.error)) + "</span>" : "") + "</span>" +
        (s === "flaky" ? '<span class="pill flaky">flaky</span>' : "") + (o.x.trace ? '<span class="pill">trace</span>' : "") +
        '<span class="time">' + dur(o.x.seconds) + "</span></a>";
    }).join("");
    return '<details class="file" open><summary><span class="name">' + esc(f.file) + "</span>" + summary +
      (f.attempts ? '<span class="pill flaky">ran ' + f.attempts + " times</span>" : "") + '<span class="time">' + dur(f.seconds) + "</span></summary>" +
      (f.error ? '<pre class="error">' + esc(f.error) + "</pre>" : "") + rows + "</details>";
  }).join("");
  return '<div class="bar-row">' + chips + search(state, "Search tests") + "</div>" +
    (cards || '<div class="empty">No test matches.</div>');
}

function strip(runs, id) {
  var seen = runs.filter(function (r) { return r.tests && r.tests[id]; });
  if (seen.length < 2) return "";
  var passed = seen.filter(function (r) { return r.tests[id].status !== "failed"; }).length;
  return section("Last " + seen.length + " runs", '<div class="strip">' + seen.map(function (r) {
    var x = r.tests[id], s = STATUS[x.status] || STATUS.skipped;
    return '<span class="cell ' + esc(x.status) + '" title="' + esc(when(r.at) + ": " + s.label + ", " + dur(x.seconds)) + '">' + s.icon + "</span>";
  }).join("") + '</div><p class="muted">Passed ' + passed + " of " + seen.length + " runs.</p>");
}

function stepsTable(steps) {
  var max = Math.max.apply(null, steps.map(function (s) { return s.seconds; })) || 1;
  return '<table class="steps"><tbody>' + steps.map(function (s) {
    return "<tr><td>" + esc(s.name) + '</td><td class="barcell"><span class="hbar" style="width:' + Math.max(0.5, s.seconds / max * 100).toFixed(1) +
      '%"></span></td><td class="num">' + dur(s.seconds) + "</td></tr>";
  }).join("") + "</tbody></table>";
}

function logsList(logs) {
  return '<ul class="logs">' + logs.map(function (l) {
    return '<li class="' + esc(l.level) + '"><span class="muted">' + esc(l.source) + " · " + esc(l.level) + (typeof l.at === "number" ? " · +" + l.at.toFixed(2) + "s" : "") +
      "</span><br><code>" + esc(l.message) + "</code></li>";
  }).join("") + "</ul>";
}

function traceBlock(x) {
  var entries = x.trace;
  return '<div class="trace" data-trace><ol class="commands" aria-label="Commands">' + entries.map(function (e, i) {
    return '<li><button type="button" data-step="' + i + '">' + icon(e.ok ? "passed" : "failed") + ' <span class="muted">+' + e.at.toFixed(2) + "s · client " + e.client + "</span> " + esc(e.detail) + "</button></li>";
  }).join("") + '</ol><div><div class="controls"><button type="button" class="small" data-move="-1">← Previous</button><button type="button" class="small" data-move="1">Next →</button><span class="muted" data-position></span></div><div data-screen></div></div></div>' +
    (x.traceDropped ? '<p class="muted">… and ' + x.traceDropped + " more commands not kept</p>" : "");
}

function testView(state, run) {
  var parts = String(state.test).split(".");
  var f = run.results[+parts[0]], x = f && list(f.tests)[+parts[1]];
  if (!x) return '<a class="back" href="' + link({ test: null }) + '">← All tests</a><div class="empty">This test is not in the report.</div>';
  var s = statusOf(x);
  var runs = DATA.history[state.kind] || [];
  return '<a class="back" href="' + link({ test: null }) + '">← All tests</a>' +
    "<h2>" + esc(x.name) + '</h2><div class="meta">' + badge(s) + ' <span class="muted">· ' + esc(f.file) + (x.line ? ":" + x.line : "") + " · " + dur(x.seconds) +
    (f.attempts ? " · its file ran " + f.attempts + " times" : "") + "</span></div>" +
    (x.error ? section("Error", '<pre class="error">' + esc(x.error) + "</pre>") : "") +
    (x.snapshot ? section("The player's screen when it failed", "<pre>" + esc(x.snapshot) + "</pre>") : "") +
    (x.trace && x.trace.length ? section("Trace: each command and the screen after it", traceBlock(x)) : "") +
    (list(x.steps).length ? section("Steps", stepsTable(x.steps)) : "") +
    (list(x.logs).length ? section("Errors and warnings the game logged", logsList(x.logs)) : "") +
    strip(runs, f.file + " › " + x.name);
}

function coverageCards(c) {
  var fn = c.functionsTotal ? c.functionsCovered / c.functionsTotal * 100 : 100;
  var br = c.branchesTotal ? c.branchesCovered / c.branchesTotal * 100 : 100;
  var card = function (label, p, detail) {
    return '<div class="card"><div class="value ' + grade(p) + '">' + pct(p) + '</div><div class="label">' + label + " · " + detail + "</div></div>";
  };
  return '<div class="cards">' + card("Lines", c.percent, c.covered + " of " + c.total) +
    card("Functions", fn, c.functionsCovered + " of " + c.functionsTotal) + card("Branches", br, c.branchesCovered + " of " + c.branchesTotal) + "</div>";
}

function coverageView(state, run) {
  var c = run.coverage;
  if (state.file) return coverageFile(state, c);
  var q = state.q.toLowerCase();
  var files = c.files.filter(function (f) { return !q || f.file.toLowerCase().indexOf(q) >= 0; });
  files.sort(function (a, b) { return a.percent - b.percent || (a.file < b.file ? -1 : 1); });
  var threshold = c.threshold > 0 ? '<p class="' + (c.percent + 1e-9 >= c.threshold ? "good" : "poor") + '">' + (c.percent + 1e-9 >= c.threshold ? "Meets" : "Below") +
    " the threshold of " + c.threshold + "%.</p>" : "";
  var rows = files.map(function (f) {
    var g = grade(f.percent);
    return "<tr><td><a href=\"" + link({ file: f.file }) + '">' + esc(f.file) + '</a></td><td class="num ' + g + '">' + pct(f.percent) +
      '</td><td><div class="meter ' + g + '"><span style="width:' + f.percent.toFixed(1) + '%"></span></div></td><td class="num">' + f.covered + "/" + f.total +
      '</td><td class="num">' + f.functionsCovered + "/" + list(f.functions).length + '</td><td class="num">' + f.branchesCovered + "/" + list(f.branches).length + "</td></tr>";
  }).join("");
  return coverageCards(c) + threshold + '<div class="bar-row">' + search(state, "Filter files") + "</div>" +
    '<table class="list"><thead><tr><th>File</th><th class="num">Lines</th><th></th><th class="num">Lines run</th><th class="num">Functions</th><th class="num">Branches</th></tr></thead><tbody>' +
    (rows || '<tr><td colspan="6" class="muted">No file matches.</td></tr>') + "</tbody></table>";
}

function coverageFile(state, c) {
  var f = c.files.filter(function (x) { return x.file === state.file; })[0];
  var back = '<a class="back" href="' + link({ file: null }) + '">← All files</a>';
  if (!f) return back + '<div class="empty">This file is not in the report.</div>';
  var counts = {};
  list(f.counts).forEach(function (pair) { counts[pair[0]] = pair[1]; });
  var arms = {};
  list(f.branches).forEach(function (b) { (arms[b.line] = arms[b.line] || []).push(b); });
  var functions = list(f.functions).slice().sort(function (a, b) { return (a.calls > 0) - (b.calls > 0) || a.line - b.line; });
  var fnRows = functions.map(function (fn) {
    return "<tr><td><a href=\"#L" + fn.line + '" data-line="' + fn.line + '">' + esc(fn.name) + '</a></td><td class="num">' + fn.line + '</td><td class="num ' + (fn.calls > 0 ? "good" : "poor") + '">' + fn.calls + "</td></tr>";
  }).join("");
  var lines = String(f.source).replace(/\r\n/g, "\n").split("\n");
  var code = lines.map(function (text, i) {
    var n = i + 1, has = Object.prototype.hasOwnProperty.call(counts, n), hits = counts[n];
    var cls = has ? (hits > 0 ? "hit" : "miss") : "";
    var here = arms[n] || [], missed = here.filter(function (b) { return b.taken === 0; });
    var mark = missed.length ? '<span class="arm" title="' + esc(missed.length + " of " + here.length + " branches on this line never taken") + '">' + (here.length - missed.length) + "/" + here.length + " branches</span>" : "";
    return '<tr id="L' + n + '" class="' + cls + '"><td class="n">' + n + '</td><td class="c">' + (has ? hits + "×" : "") + '</td><td class="b">' + mark + "</td><td>" + esc(text) + "</td></tr>";
  }).join("");
  return back + "<h2>" + esc(f.file) + "</h2>" + coverageCards({
    percent: f.percent, covered: f.covered, total: f.total, functionsCovered: f.functionsCovered, functionsTotal: list(f.functions).length,
    branchesCovered: f.branchesCovered, branchesTotal: list(f.branches).length
  }) + (fnRows ? section("Functions", '<table class="list"><thead><tr><th>Function</th><th class="num">Line</th><th class="num">Calls</th></tr></thead><tbody>' + fnRows + "</tbody></table>") : "") +
    section("Source", '<table class="code"><tbody>' + code + "</tbody></table>");
}

// A chart's frame: the y scale from 0 to `max`, with recessive grid lines and labels.
function frame(width, height, max, format) {
  var out = "";
  [0, 0.5, 1].forEach(function (f) {
    var y = 8 + (height - 30) * (1 - f);
    out += '<line class="grid" x1="44" x2="' + (width - 8) + '" y1="' + y + '" y2="' + y + '"></line><text x="38" y="' + (y + 4) + '" text-anchor="end">' + esc(format(max * f)) + "</text>";
  });
  return out;
}
function topRounded(x, y, w, h, r) {
  r = Math.min(r, w / 2, h);
  return "M" + x + "," + (y + h) + "V" + (y + r) + "Q" + x + "," + y + " " + (x + r) + "," + y + "H" + (x + w - r) + "Q" + (x + w) + "," + y + " " + (x + w) + "," + (y + r) + "V" + (y + h) + "Z";
}
// Bars per run, each stacked from `keys` (bottom first); `tipOf` is the hover text of a run.
function barChart(runs, keys, colors, valueOf, max, format, tipOf, label) {
  var W = 860, H = 200, plotW = W - 44 - 8, plotH = H - 30;
  var band = plotW / Math.max(runs.length, 1), bw = Math.max(3, Math.min(28, band * 0.7));
  var y = function (v) { return 8 + plotH * (1 - v / max); };
  var every = Math.ceil(runs.length / 8);
  var out = '<svg class="chart" viewBox="0 0 ' + W + " " + H + '" role="img" aria-label="' + esc(label) + '">' + frame(W, H, max, format);
  runs.forEach(function (r, i) {
    var x = 44 + band * i + (band - bw) / 2, acc = 0;
    var shown = keys.filter(function (k) { return valueOf(r, k) > 0; });
    shown.forEach(function (k, j) {
      // A 2px gap of the surface between a segment and the one below it.
      var v = valueOf(r, k), top = y(acc + v), bottom = y(acc);
      var h = Math.max(1, bottom - top - (j > 0 ? 2 : 0));
      out += j === shown.length - 1 ? '<path d="' + topRounded(x, top, bw, h, 4) + '" fill="' + colors[k] + '"></path>' : '<rect x="' + x + '" y="' + top + '" width="' + bw + '" height="' + h + '" fill="' + colors[k] + '"></rect>';
      acc += v;
    });
    if (i % every === 0 || i === runs.length - 1) out += '<text x="' + (x + bw / 2) + '" y="' + (H - 6) + '" text-anchor="middle">' + esc(day(r.at)) + "</text>";
    out += '<rect class="hit" tabindex="0" x="' + (44 + band * i) + '" y="8" width="' + band + '" height="' + plotH + '" data-tip="' + esc(tipOf(r)) + '"></rect>';
  });
  return out + "</svg>";
}

function insightsView(state, run) {
  var runs = DATA.history[state.kind] || [];
  var out = "";
  if (runs.length) {
    var keys = ["passed", "flaky", "failed", "skipped"];
    var colors = { passed: "var(--good)", flaky: "var(--flaky)", failed: "var(--bad)", skipped: "var(--skip)" };
    var count = function (r, k) { return (r[k] || 0) + (k === "failed" ? r.broken || 0 : 0); };
    var most = Math.max.apply(null, runs.map(function (r) { return keys.reduce(function (s, k) { return s + count(r, k); }, 0); })) || 1;
    most = Math.ceil(most / 2) * 2; // even, so the middle grid line is a whole number of tests
    var tipOf = function (r) {
      return when(r.at) + "\n" + keys.map(function (k) { return STATUS[k].label + ": " + count(r, k); }).join("\n") + (r.broken ? "\n(" + r.broken + " files did not run)" : "") + "\nTook " + dur(r.seconds);
    };
    out += section("Tests per run, last " + runs.length, '<div class="legend">' + keys.map(function (k) { return '<span style="--swatch:' + colors[k] + '">' + STATUS[k].label + "</span>"; }).join("") + "</div>" +
      barChart(runs, keys, colors, count, most, function (v) { return String(Math.round(v)); }, tipOf, "Tests per run by status"));
    var slowestRun = Math.max.apply(null, runs.map(function (r) { return r.seconds; })) || 1;
    out += section("Time per run", barChart(runs, ["seconds"], { seconds: "var(--series)" }, function (r) { return r.seconds; }, slowestRun, dur,
      function (r) { return when(r.at) + "\nTook " + dur(r.seconds); }, "Time per run"));
    out += '<details><summary>Show the runs as a table</summary><table class="list"><thead><tr><th>Run</th><th class="num">Passed</th><th class="num">Flaky</th><th class="num">Failed</th><th class="num">Skipped</th><th class="num">Files that did not run</th><th class="num">Time</th></tr></thead><tbody>' +
      runs.slice().reverse().map(function (r) {
        return "<tr><td>" + esc(when(r.at)) + '</td><td class="num">' + (r.passed || 0) + '</td><td class="num">' + (r.flaky || 0) + '</td><td class="num">' + (r.failed || 0) + '</td><td class="num">' +
          (r.skipped || 0) + '</td><td class="num">' + (r.broken || 0) + '</td><td class="num">' + dur(r.seconds) + "</td></tr>";
      }).join("") + "</tbody></table></details>";

    var stats = {};
    runs.forEach(function (r) {
      Object.keys(r.tests || {}).forEach(function (id) {
        var t = r.tests[id];
        var s = stats[id] || (stats[id] = { id: id, runs: 0, flaky: 0, failed: 0, changes: 0, last: null, total: 0 });
        s.runs++; s.total += t.seconds || 0;
        if (t.status === "flaky") s.flaky++;
        if (t.status === "failed") s.failed++;
        if (t.status !== "skipped") {
          var ok = t.status !== "failed";
          if (s.last !== null && s.last !== ok) s.changes++;
          s.last = ok;
        }
      });
    });
    var flaky = Object.keys(stats).map(function (id) { return stats[id]; }).filter(function (s) { return s.flaky + s.changes > 0; })
      .sort(function (a, b) { return (b.flaky + b.changes) - (a.flaky + a.changes) || b.failed - a.failed; }).slice(0, 10);
    out += section("Flakiest tests", flaky.length ? '<table class="list"><thead><tr><th>Test</th><th class="num">Flaky</th><th class="num">Failed</th><th class="num">Changed between pass and fail</th><th class="num">Runs</th><th>History</th></tr></thead><tbody>' +
      flaky.map(function (s) {
        return "<tr><td>" + esc(s.id) + '</td><td class="num">' + s.flaky + '</td><td class="num">' + s.failed + '</td><td class="num">' + s.changes + '</td><td class="num">' + s.runs + '</td><td><div class="strip">' +
          runs.filter(function (r) { return r.tests && r.tests[s.id]; }).map(function (r) {
            var t = r.tests[s.id], st = STATUS[t.status] || STATUS.skipped;
            return '<span class="cell ' + esc(t.status) + '" title="' + esc(when(r.at) + ": " + st.label) + '">' + st.icon + "</span>";
          }).join("") + "</div></td></tr>";
      }).join("") + "</tbody></table>" : '<div class="empty">No test was flaky or changed between passing and failing in the last ' + runs.length + " runs.</div>");
    var averages = stats;
  }
  var all = [];
  run.results.forEach(function (f, fi) { list(f.tests).forEach(function (x, ti) { all.push({ f: f, x: x, id: fi + "." + ti }); }); });
  all.sort(function (a, b) { return b.x.seconds - a.x.seconds; });
  out += section("Slowest tests in this run", all.length ? '<table class="list"><thead><tr><th>Test</th><th>File</th><th class="num">Time</th><th class="num">Average over recent runs</th></tr></thead><tbody>' +
    all.slice(0, 10).map(function (o) {
      var s = averages && averages[o.f.file + " › " + o.x.name];
      return '<tr><td><a href="' + link({ view: "tests", test: o.id }) + '">' + esc(o.x.name) + "</a></td><td>" + esc(o.f.file) + '</td><td class="num">' + dur(o.x.seconds) + '</td><td class="num">' + (s && s.runs > 1 ? dur(s.total / s.runs) : "–") + "</td></tr>";
    }).join("") + "</tbody></table>" : '<div class="empty">No tests ran.</div>');
  var files = run.results.slice().sort(function (a, b) { return b.seconds - a.seconds; }).slice(0, 10);
  out += section("Slowest spec files", '<table class="list"><thead><tr><th>File</th><th class="num">Tests</th><th class="num">Time</th></tr></thead><tbody>' + files.map(function (f) {
    return "<tr><td>" + esc(f.file) + '</td><td class="num">' + list(f.tests).length + '</td><td class="num">' + dur(f.seconds) + "</td></tr>";
  }).join("") + "</tbody></table>");
  return out;
}

function wireTrace(x) {
  var root = app.querySelector("[data-trace]");
  if (!root) return;
  var buttons = root.querySelectorAll("[data-step]");
  var screen = root.querySelector("[data-screen]"), position = root.querySelector("[data-position]");
  var current = 0;
  function select(i, focus) {
    current = Math.max(0, Math.min(x.trace.length - 1, i));
    var e = x.trace[current];
    buttons.forEach(function (b, j) { if (j === current) b.setAttribute("aria-current", "true"); else b.removeAttribute("aria-current"); });
    if (focus) buttons[current].focus();
    buttons[current].scrollIntoView({ block: "nearest" });
    position.textContent = "Command " + (current + 1) + " of " + x.trace.length + " · took " + dur(e.seconds);
    screen.innerHTML = (e.error ? '<pre class="error">' + esc(e.error) + "</pre>" : "") +
      (e.screen ? "<pre>" + esc(e.screen) + "</pre>" : '<p class="muted">No screen was kept for this command.</p>');
  }
  root.addEventListener("click", function (event) {
    var step = event.target.closest("[data-step]"), move = event.target.closest("[data-move]");
    if (step) select(+step.getAttribute("data-step"), false);
    if (move) select(current + +move.getAttribute("data-move"), false);
  });
  root.addEventListener("keydown", function (event) {
    if (!event.target.closest("[data-step]")) return;
    if (event.key === "ArrowDown") { select(current + 1, true); event.preventDefault(); }
    if (event.key === "ArrowUp") { select(current - 1, true); event.preventDefault(); }
  });
  var failed = x.trace.findIndex(function (e) { return !e.ok; });
  select(failed >= 0 ? failed : x.trace.length - 1, false);
}

function showTip(text, x, y) {
  tip.textContent = text;
  tip.hidden = false;
  var w = tip.offsetWidth, h = tip.offsetHeight;
  tip.style.left = Math.min(window.innerWidth - w - 8, x + 12) + "px";
  tip.style.top = Math.max(8, y - h - 12) + "px";
}
function wireTips() {
  app.querySelectorAll("[data-tip]").forEach(function (el) {
    el.addEventListener("mousemove", function (event) { showTip(el.getAttribute("data-tip"), event.clientX, event.clientY); });
    el.addEventListener("focus", function () { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left + r.width / 2, r.top); });
    el.addEventListener("mouseleave", function () { tip.hidden = true; });
    el.addEventListener("blur", function () { tip.hidden = true; });
  });
}

function render() {
  var state = readState();
  var run = DATA.runs[state.kind];
  tip.hidden = true;
  if (!run) { app.innerHTML = '<main><div class="empty">This report has no runs.</div></main>'; return; }
  var body;
  if (state.view === "coverage" && run.coverage) body = coverageView(state, run);
  else if (state.view === "insights") body = insightsView(state, run);
  else if (state.test) body = testView(state, run);
  else body = testsView(state, run);
  app.innerHTML = header(state, run) + "<main>" + body + "</main>";
  document.title = (DATA.project ? DATA.project + " · " : "") + "Playthrough report";
  var input = app.querySelector("[data-search]");
  if (input) input.addEventListener("input", function () {
    history.replaceState(null, "", link({ q: input.value }));
    render();
    var again = app.querySelector("[data-search]");
    again.focus();
    again.setSelectionRange(again.value.length, again.value.length);
  });
  if (state.test && state.view === "tests") {
    var parts = String(state.test).split("."), f = run.results[+parts[0]], x = f && list(f.tests)[+parts[1]];
    if (x && x.trace && x.trace.length) wireTrace(x);
  }
  wireTips();
}

app.addEventListener("click", function (event) {
  var line = event.target.closest("[data-line]");
  if (!line) return;
  event.preventDefault();
  var row = document.getElementById("L" + line.getAttribute("data-line"));
  if (row) row.scrollIntoView({ block: "center" });
});
document.addEventListener("keydown", function (event) {
  var input = app.querySelector("[data-search]");
  if (event.key === "/" && input && document.activeElement !== input) { input.focus(); event.preventDefault(); }
});
window.addEventListener("hashchange", function () { render(); window.scrollTo(0, 0); });
render();
})();
]==]

return page
