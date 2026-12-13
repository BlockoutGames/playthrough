--!strict
-- The HTML report's script: it reads the run data embedded in the page and draws its pages from
-- it. Dashboard: the run's numbers, trends, what needs attention and each spec file's health.
-- Tests: a file tree, filters, search, grouping and sorting, and each test's error (with an
-- expected and received diff and the source around the failing line), attempts, trace, steps,
-- logs and history; on a wide screen the open test shows in a pane beside the list. Failures,
-- grouped by error. Flaky tests. Performance: the slowest tests and files. History: the trends,
-- the kept runs and a comparison. Coverage: the totals, trend, spread, gaps and a comparison,
-- then every file in a folder tree and a table, each file's source marked line by line.
-- Environment. Everything that changes the view is kept in the address.
--
-- Only what is on screen is built: a test's details when it is opened, a file's tests when its
-- group is opened, a covered file's source when it is opened, so a big report stays quick. All text from the data goes
-- through esc().

return [==[
(function () {
"use strict";
var DATA = JSON.parse(document.getElementById("playthrough-data").textContent);
var KINDS = Object.keys(DATA.runs || {}).sort();
var LABEL = { "end-to-end": "End-to-end", unit: "Unit" };
var STATUS = {
  passed: { icon: "✓", label: "Passed" },
  failed: { icon: "✗", label: "Failed" },
  flaky: { icon: "↻", label: "Flaky" },
  skipped: { icon: "–", label: "Skipped" },
  missing: { icon: "·", label: "Not in this run" }
};
var CODE = { p: "passed", f: "failed", k: "flaky", s: "skipped", ".": "missing" };
var RANK = { failed: 0, flaky: 1, skipped: 2, passed: 3 };
var app = document.getElementById("app"), tip = document.getElementById("tip"), live = document.getElementById("live");
var NS = "http://www.w3.org/2000/svg";

// ---------------------------------------------------------------- helpers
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
function short(t) { return new Date(t * 1000).toLocaleString(undefined, { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" }); }
function day(t) { var d = new Date(t * 1000); return (d.getMonth() + 1) + "/" + d.getDate(); }
// Rounded as the terminal rounds, except that nothing short of everything shows as 100%.
function pct(n) { var r = Math.round(n * 10) / 10; if (r >= 100 && n < 100) r = 99.9; return r.toFixed(1) + "%"; }
function grade(p) { return p >= 90 ? "good" : p >= 60 ? "fair" : "poor"; }
function plural(n, one, many) { return n + " " + (n === 1 ? one : many || one + "s"); }
function statusOf(t) { return t.flaky ? "flaky" : t.status; }
function firstLine(text) { return String(text || "").split("\n")[0]; }
function icon(status) {
  var s = STATUS[status] || STATUS.missing;
  return '<span class="icon ' + status + '" role="img" aria-label="' + s.label + '" title="' + s.label + '">' + s.icon + "</span>";
}
function badge(status) {
  var s = STATUS[status] || STATUS.missing;
  return '<span class="status ' + status + '"><span aria-hidden="true">' + s.icon + "</span> " + s.label + "</span>";
}
function section(title, body, extra) {
  return '<section class="block"><div class="block-head"><h3>' + esc(title) + "</h3>" + (extra || "") + "</div>" + body + "</section>";
}
// A card of a page's grid; `span` is c-3, c-4, c-6, c-8 or c-12 (see the stylesheet's grid).
function card(span, title, body, extra) {
  return '<section class="panel ' + span + '"><div class="panel-head"><h3>' + esc(title) + "</h3>" + (extra || "") + "</div>" + body + "</section>";
}
function empty(html) { return '<div class="empty">' + html + "</div>"; }
function say(text) { live.textContent = ""; setTimeout(function () { live.textContent = text; }, 30); }
// Of the tests that ran (not skipped), how many passed; a file that did not run has no tests to count.
function passRate(r) {
  var ran = (r.passed || 0) + (r.flaky || 0) + (r.failed || 0);
  return ran ? ((r.passed || 0) + (r.flaky || 0)) / ran * 100 : null;
}
// A change against the last run: ▲ or ▼ and the amount, coloured by whether up is good.
function delta(now, before, upIsGood, format) {
  if (before == null || now == null) return "";
  var d = now - before;
  if (Math.abs(d) < 1e-9) return '<span class="delta same">no change</span>';
  var up = d > 0, tone = upIsGood == null ? "same" : up === upIsGood ? "good" : "bad";
  return '<span class="delta ' + tone + '" title="Since the last run"><span aria-hidden="true">' + (up ? "▲" : "▼") + "</span><span class=\"sr-only\">" + (up ? "up" : "down") + "</span> " + esc(format(Math.abs(d))) + "</span>";
}

// ---------------------------------------------------------------- the address
var KEYS = { kind: null, view: "dashboard", s: "all", q: "", test: null, g: "file", o: "run", "in": "", cmp: "", lv: "all", ls: "", lq: "", cv: "overview", file: null, cq: "", co: "lines", cin: "", ccmp: "" };
var PAGES = [["dashboard", "Dashboard"], ["tests", "Tests"], ["failures", "Failures"], ["flaky", "Flaky"], ["performance", "Performance"], ["history", "History"], ["coverage", "Coverage"], ["environment", "Environment"]];
function pagesOf(run) { return PAGES.filter(function (p) { return p[0] !== "coverage" || run.coverage; }); }
function readState() {
  var p = new URLSearchParams(location.hash.slice(1)), s = {};
  Object.keys(KEYS).forEach(function (k) { var v = p.get(k); s[k] = v === null ? KEYS[k] : v; });
  if (KINDS.indexOf(s.kind) < 0) s.kind = KINDS[0];
  // Old links to Insights, and a page this run lacks, land on the dashboard.
  if (s.kind && !pagesOf(DATA.runs[s.kind]).some(function (p) { return p[0] === s.view; })) s.view = "dashboard";
  return s;
}
// The test list gets a pane for the open test beside it from this width on.
var WIDE_QUERY = window.matchMedia ? window.matchMedia("(min-width: 1600px)") : null;
function wide() { return !!(WIDE_QUERY && WIDE_QUERY.matches); }
function link(changes) {
  var s = Object.assign(readState(), changes), p = new URLSearchParams();
  if (!s.test) { s.lv = KEYS.lv; s.ls = KEYS.ls; s.lq = KEYS.lq; } // the log filters belong to the open test
  p.set("kind", s.kind);
  Object.keys(KEYS).forEach(function (k) { if (k !== "kind" && s[k] != null && s[k] !== KEYS[k]) p.set(k, s[k]); });
  return "#" + p.toString();
}

// ---------------------------------------------------------------- the run and its history
var CACHE = {};
function totals(run) {
  var t = { all: 0, passed: 0, failed: 0, flaky: 0, skipped: 0, broken: 0 };
  run.results.forEach(function (f) {
    if (f.error) t.broken++;
    list(f.tests).forEach(function (x) { t.all++; t[statusOf(x)]++; });
  });
  return t;
}
// The history comes compact: one list of test ids, and per run a letter per id (p passed, f failed,
// k flaky, s skipped, "." not in the run) and each test's time in milliseconds.
function code(c, ri, id) {
  var r = c.runs[ri], i = c.index[id];
  return r && i !== undefined && typeof r.s === "string" ? r.s.charAt(i) || "." : ".";
}
function ctx(kind) {
  if (CACHE[kind]) return CACHE[kind];
  var run = DATA.runs[kind];
  var tests = [];
  run.results.forEach(function (f, fi) {
    list(f.tests).forEach(function (x, ti) {
      var parts = String(x.name).split(" › ");
      tests.push({ fi: fi, ti: ti, f: f, x: x, key: fi + "." + ti, id: f.file + " › " + x.name, status: statusOf(x), parts: parts, hay: null });
    });
  });
  var H = (DATA.history || {})[kind] || {}, runs = list(H.runs), index = {};
  list(H.ids).forEach(function (id, i) { index[id] = i; });
  var cur = -1;
  for (var i = runs.length - 1; i >= 0; i--) if (runs[i].at === run.startedAt) { cur = i; break; }
  var c = { kind: kind, run: run, tests: tests, runs: runs, index: index, cur: cur, prev: cur >= 0 ? cur - 1 : runs.length - 1, totals: totals(run), byKey: {} };
  c.before = c.prev >= 0 ? runs[c.prev] : null;
  tests.forEach(function (t) {
    c.byKey[t.key] = t;
    t.change = "";
    if (!c.before) return;
    var was = code(c, c.prev, t.id);
    if (t.status === "failed") t.change = was === "f" ? "still" : "new";
    else if (was === "f" && t.status !== "skipped") t.change = "fixed";
    else if (was === ".") t.change = "added";
  });
  CACHE[kind] = c;
  return c;
}
// A test's outcome in each kept run, oldest first, ending with this run.
function pastOf(c, t) {
  if (t.past) return t.past;
  var out = [], i = c.index[t.id];
  c.runs.forEach(function (r, ri) {
    if (ri === c.cur) return;
    var ch = i === undefined || typeof r.s !== "string" ? "." : r.s.charAt(i) || ".";
    out.push({ at: r.at, status: CODE[ch] || "missing", ms: i === undefined ? 0 : list(r.d)[i] || 0 });
  });
  out.push({ at: c.run.startedAt, status: t.status, ms: Math.round((t.x.seconds || 0) * 1000), now: true });
  t.past = out;
  return out;
}
// How often a test's outcome was unstable: flaky, or the opposite of its run before.
function stability(past) {
  var seen = 0, unstable = 0, last = null, flaky = 0, failed = 0, total = 0;
  past.forEach(function (p) {
    if (p.status === "missing" || p.status === "skipped") return;
    seen++; total += p.ms;
    var ok = p.status !== "failed";
    if (p.status === "flaky") flaky++;
    if (!ok) failed++;
    if (p.status === "flaky" || (last !== null && last !== ok)) unstable++;
    last = ok;
  });
  return { seen: seen, unstable: unstable, flaky: flaky, failed: failed, rate: seen ? unstable / seen * 100 : 0, average: seen ? total / seen : 0 };
}
// The failing streak that ends with this run.
function streak(past) {
  var n = 0;
  for (var i = past.length - 1; i >= 0 && past[i].status === "failed"; i--) n++;
  return { n: n, since: n ? past[past.length - n] : null, all: n === past.length };
}
function hay(t) {
  if (t.hay === null) {
    t.hay = (t.f.file + "\n" + t.x.name + "\n" + (t.x.error || "") + "\n" + list(t.x.logs).map(function (l) { return l.message; }).join("\n")).toLowerCase();
  }
  return t.hay;
}
function inFolder(state, file) { return !state["in"] || file === state["in"] || file.indexOf(state["in"] + "/") === 0; }
function matches(state, t) {
  if (state.s === "new" || state.s === "fixed") { if (t.change !== state.s) return false; }
  else if (state.s !== "all" && t.status !== state.s) return false;
  if (!inFolder(state, t.f.file)) return false;
  return !state.q || hay(t).indexOf(state.q.toLowerCase()) >= 0;
}
function brokenShown(state, f) {
  return !!f.error && (state.s === "all" || state.s === "failed") && inFolder(state, f.file) &&
    (!state.q || (f.file + "\n" + f.error).toLowerCase().indexOf(state.q.toLowerCase()) >= 0);
}
function describeOf(t) { return t.parts.slice(0, -1).join(" › "); }
// The tests the filters let through, in the order the list shows them.
function ordered(state, c) {
  var items = c.tests.filter(function (t) { return matches(state, t); });
  var by = { name: function (a, b) { return a.x.name.localeCompare(b.x.name); }, duration: function (a, b) { return b.x.seconds - a.x.seconds; }, status: function (a, b) { return RANK[a.status] - RANK[b.status]; } }[state.o];
  var within = function (a, b) { return (by ? by(a, b) : 0) || a.fi - b.fi || a.ti - b.ti; };
  if (state.g === "none") return items.sort(within);
  var rank = fileRanks(state, c), block = {};
  if (state.g === "describe") c.tests.forEach(function (t) { var k = t.fi + "|" + describeOf(t); if (!(k in block)) block[k] = t.ti; });
  return items.sort(function (a, b) {
    return rank[a.fi] - rank[b.fi] || (state.g === "describe" ? block[a.fi + "|" + describeOf(a)] - block[b.fi + "|" + describeOf(b)] : 0) || within(a, b);
  });
}
function fileRanks(state, c) {
  var files = c.run.results.map(function (f, fi) {
    var worst = f.error ? 0 : 3;
    list(f.tests).forEach(function (x) { worst = Math.min(worst, RANK[statusOf(x)]); });
    return { f: f, fi: fi, worst: worst };
  });
  if (state.o === "duration") files.sort(function (a, b) { return b.f.seconds - a.f.seconds || a.fi - b.fi; });
  else if (state.o === "name") files.sort(function (a, b) { return a.f.file.localeCompare(b.f.file); });
  else if (state.o === "status") files.sort(function (a, b) { return a.worst - b.worst || a.fi - b.fi; });
  var rank = {};
  files.forEach(function (o, i) { rank[o.fi] = i; });
  return rank;
}

// ---------------------------------------------------------------- the header
function header(state, c) {
  var run = c.run, t = c.totals;
  var kinds = KINDS.length > 1 ? '<nav class="kinds" aria-label="Kind of tests">' + KINDS.map(function (k) {
    return '<a href="' + link({ kind: k, test: null, file: null, "in": "", cmp: "" }) + '"' + (k === state.kind ? ' aria-current="page"' : "") + ">" + esc(LABEL[k] || k) + "</a>";
  }).join("") + "</nav>" : "";
  // A count beside a tab where it tells something: how many failed, were flaky, are covered.
  var counts = {
    tests: [t.all, ""],
    failures: t.failed + t.broken ? [t.failed + t.broken, "bad"] : null,
    flaky: t.flaky ? [t.flaky, "warn"] : null,
    coverage: run.coverage ? [pct(run.coverage.percent), ""] : null
  };
  var nav = '<nav class="views" aria-label="Pages">' + pagesOf(run).map(function (v) {
    var href = link({ view: v[0] });
    var n = counts[v[0]];
    return '<a href="' + href + '"' + (state.view === v[0] ? ' aria-current="page"' : "") + ">" + v[1] + (n ? ' <span class="tab-n ' + n[1] + '">' + n[0] + "</span>" : "") + "</a>";
  }).join("") + "</nav>";
  var bad = t.failed + t.broken;
  var verdict = bad > 0 ? '<span class="status failed"><span aria-hidden="true">✗</span> ' + bad + " failed</span>" : t.all ? '<span class="status passed"><span aria-hidden="true">✓</span> All passed</span>' : '<span class="status skipped">No tests ran</span>';
  var logo = document.querySelector('link[rel="icon"]');
  var theme = document.documentElement.getAttribute("data-theme") || "system";
  var tools = '<div class="tools">' +
    '<button type="button" class="small" data-download title="Download this run as JSON">Download JSON</button>' +
    '<button type="button" class="small" data-theme-toggle aria-label="Colour theme: ' + theme + '. Change it">Theme: ' + theme + "</button>" +
    '<button type="button" class="small" data-help aria-label="Keyboard shortcuts" title="Keyboard shortcuts (?)">?</button></div>';
  return '<header class="app"><div class="top"><h1>' + (logo ? '<img class="logo" src="' + logo.href + '" alt="">' : "") + esc(DATA.project) + ' <span class="muted">· ' + esc(LABEL[state.kind] || state.kind) + " tests</span></h1>" + kinds +
    '<div class="meta">' + verdict + ' <span class="muted">· ' + esc(when(run.startedAt)) + " · took " + dur(run.seconds) +
    (run.shards > 1 ? " · " + run.shards + " shards merged" : "") + " · " + plural(t.all, "test") + " in " + plural(run.results.length, "file") + "</span></div>" + tools + "</div>" + nav + "</header>";
}

// ---------------------------------------------------------------- the summary of a run
function segments(t) {
  var parts = [["passed", t.passed], ["flaky", t.flaky], ["failed", t.failed + t.broken], ["skipped", t.skipped]];
  var all = parts.reduce(function (s, p) { return s + p[1]; }, 0);
  var label = parts.map(function (p) { return p[1] + " " + STATUS[p[0]].label.toLowerCase(); }).join(", ");
  var bar = all ? '<div class="seg" role="img" aria-label="' + esc(label) + '">' + parts.filter(function (p) { return p[1] > 0; }).map(function (p) {
    return '<span class="' + p[0] + '" style="flex:' + p[1] + '" data-tip="' + esc(STATUS[p[0]].label + ": " + p[1] + " (" + pct(p[1] / all * 100) + ")") + '"></span>';
  }).join("") + "</div>" : "";
  var legend = '<div class="seg-legend">' + parts.map(function (p) {
    return '<span class="' + p[0] + '"><span class="swatch" aria-hidden="true"></span>' + badge(p[0]) + " <b>" + p[1] + "</b>" + (p[0] === "failed" && t.broken ? ' <span class="muted">(' + plural(t.broken, "file") + " did not run)</span>" : "") + "</span>";
  }).join("") + "</div>";
  return bar + legend;
}
// The run's numbers as tiles, each with its change since the last run, then the split by status
// and what changed. The pass rate is the page's one hero figure.
function overview(state, c) {
  var t = c.totals, b = c.before, rate = passRate(t), was = b ? passRate(b) : null, cov = c.run.coverage;
  var counts = { "new": 0, still: 0, fixed: 0, added: 0 };
  c.tests.forEach(function (x) { if (x.change) counts[x.change]++; });
  var tile = function (label, value, change, sub) {
    return '<div class="kpi"><div class="label">' + label + '</div><div class="value">' + value + '</div><div class="sub">' + (change || "") + (sub ? " " + sub : "") + "</div></div>";
  };
  var hero = '<div class="kpi hero"><div class="label">Pass rate</div><div class="value ' + (rate == null ? "" : grade(rate)) + '">' + (rate == null ? "–" : pct(rate)) + "</div>" +
    '<div class="sub">' + delta(rate, was, true, function (d) { return d.toFixed(1) + " pts"; }) + ' <span class="muted">' + (t.all ? plural(t.passed + t.flaky, "test") + " of " + (t.all - t.skipped) + " that ran passed" : "nothing ran") + "</span></div></div>";
  var tiles = tile("Tests", t.all, b ? delta(t.all, (b.passed || 0) + (b.failed || 0) + (b.flaky || 0) + (b.skipped || 0), null, String) : "") +
    tile("Failed", '<span class="' + (t.failed + t.broken ? "poor" : "") + '">' + (t.failed + t.broken) + "</span>", b ? delta(t.failed + t.broken, (b.failed || 0) + (b.broken || 0), false, String) : "") +
    tile("Flaky", '<span class="' + (t.flaky ? "fair" : "") + '">' + t.flaky + "</span>", b ? delta(t.flaky, b.flaky || 0, false, String) : "") +
    tile("Skipped", t.skipped, b ? delta(t.skipped, b.skipped || 0, null, String) : "") +
    tile("Duration", dur(c.run.seconds), b ? delta(c.run.seconds, b.seconds, false, dur) : "") +
    (cov ? tile("Line coverage", '<span class="' + cgrade(cov, cov.percent) + '">' + pct(cov.percent) + "</span>", "", '<span class="muted">' + cov.covered + " of " + cov.total + " lines</span>") : "");
  var changes = "";
  if (b) {
    var chip = function (key, label, cls) {
      return counts[key] ? '<a class="chip ' + cls + '" href="' + link({ view: "tests", test: null, s: key === "still" ? "failed" : key === "added" ? "all" : key }) + '">' + label + " <b>" + counts[key] + "</b></a>" : "";
    };
    changes = '<div class="changes"><span class="muted">Since the last run (' + esc(short(b.at)) + "):</span> " +
      (counts["new"] + counts.still + counts.fixed + counts.added ? chip("new", '<span aria-hidden="true">✗</span> New failures', "failed") + chip("still", "Still failing", "failed") +
        chip("fixed", '<span aria-hidden="true">✓</span> Fixed', "passed") + (counts.added ? '<span class="muted">' + plural(counts.added, "new test") + "</span>" : "") : '<span class="muted">no test changed its result.</span>') + "</div>";
  } else {
    changes = '<p class="changes muted">This is the first run kept for ' + esc(LABEL[c.kind] || c.kind) + " tests. Run again, and keep the report folder between runs, to see what changed.</p>";
  }
  return '<section class="panel c-12" aria-label="Summary of this run"><div class="kpis">' + hero + tiles + "</div>" + segments(t) + changes + "</section>";
}

// ---------------------------------------------------------------- the tests view
function treeOf(c) {
  var root = { name: "", path: "", folders: {}, files: [], n: 0, bad: 0 };
  c.run.results.forEach(function (f) {
    var segs = f.file.split("/"), node = root;
    var n = list(f.tests).length, bad = list(f.tests).filter(function (x) { return x.status === "failed"; }).length + (f.error ? 1 : 0);
    root.n += n; root.bad += bad;
    for (var i = 0; i < segs.length - 1; i++) {
      node = node.folders[segs[i]] || (node.folders[segs[i]] = { name: segs[i], path: segs.slice(0, i + 1).join("/"), folders: {}, files: [], n: 0, bad: 0 });
      node.n += n; node.bad += bad;
    }
    node.files.push({ name: segs[segs.length - 1], path: f.file, n: n, bad: bad });
  });
  return root;
}
function treeView(state, c) {
  var out = [];
  function counts(node) {
    return '<span class="n">' + node.n + "</span>" + (node.bad ? '<span class="bad" aria-label="' + node.bad + ' failed"><span aria-hidden="true">✗ ' + node.bad + "</span></span>" : "");
  }
  function item(node, depth, isFolder) {
    var current = state["in"] === node.path;
    out.push('<li><a href="' + link({ "in": current && node.path ? "" : node.path }) + '" style="--d:' + depth + '"' + (current ? ' aria-current="true"' : "") + (isFolder ? ' class="folder"' : "") + ">" +
      '<span class="label" title="' + esc(node.path || "All files") + '">' + esc(node.name || "All files") + (isFolder && node.name ? "/" : "") + "</span>" + counts(node) + "</a></li>");
  }
  function walk(node, depth) {
    Object.keys(node.folders).sort().forEach(function (key) {
      var child = node.folders[key], name = child.name;
      // A folder holding only one folder shows as one line: tests/cli, not tests then cli.
      while (!child.files.length && Object.keys(child.folders).length === 1) { child = child.folders[Object.keys(child.folders)[0]]; name += "/" + child.name; }
      item({ name: name, path: child.path, n: child.n, bad: child.bad }, depth, true);
      walk(child, depth + 1);
    });
    node.files.slice().sort(function (a, b) { return a.name.localeCompare(b.name); }).forEach(function (file) { item(file, depth, false); });
  }
  var root = treeOf(c);
  item(root, 0, false);
  walk(root, 0);
  return '<h2 class="aside-title">Spec files</h2><ul class="tree-list">' + out.join("") + "</ul>";
}
function chips(state, c) {
  var t = c.totals;
  var kinds = ["all", "failed", "flaky", "passed", "skipped"];
  var counts = { all: t.all, failed: t.failed + t.broken, flaky: t.flaky, passed: t.passed, skipped: t.skipped };
  var out = kinds.map(function (s) {
    var label = s === "all" ? "All" : '<span aria-hidden="true">' + STATUS[s].icon + "</span> " + STATUS[s].label;
    return '<a class="chip ' + s + '" href="' + link({ s: s }) + '"' + (state.s === s ? ' aria-current="true"' : "") + ">" + label + " <b>" + counts[s] + "</b></a>";
  });
  if (c.before) {
    var n = { "new": 0, fixed: 0 };
    c.tests.forEach(function (x) { if (x.change in n) n[x.change]++; });
    if (n["new"] || state.s === "new") out.push('<a class="chip failed" href="' + link({ s: "new" }) + '"' + (state.s === "new" ? ' aria-current="true"' : "") + ">New failures <b>" + n["new"] + "</b></a>");
    if (n.fixed || state.s === "fixed") out.push('<a class="chip passed" href="' + link({ s: "fixed" }) + '"' + (state.s === "fixed" ? ' aria-current="true"' : "") + ">Fixed <b>" + n.fixed + "</b></a>");
  }
  return out.join("");
}
function mini(c, t) {
  var past = pastOf(c, t).slice(-10);
  if (past.length < 2) return "";
  var n = {};
  past.forEach(function (p) { n[p.status] = (n[p.status] || 0) + 1; });
  var label = "Last " + past.length + " runs: " + Object.keys(n).map(function (k) { return n[k] + " " + STATUS[k].label.toLowerCase(); }).join(", ");
  return '<span class="mini" role="img" aria-label="' + esc(label) + '" title="' + esc(label) + '">' + past.map(function (p) { return '<i class="' + p.status + '"></i>'; }).join("") + "</span>";
}
function pills(c, t, detail) {
  var x = t.x, out = "";
  if (t.change === "new") out += '<span class="pill failed">new failure</span>';
  if (t.change === "still") { var s = streak(pastOf(c, t)); out += '<span class="pill muted">failing ' + (s.all ? "every kept run" : plural(s.n, "run")) + "</span>"; }
  if (t.change === "fixed") out += '<span class="pill good">fixed</span>';
  if (t.change === "added") out += '<span class="pill muted">new test</span>';
  if (t.status === "flaky" && !detail) out += '<span class="pill flaky">flaky</span>';
  if (list(x.earlier).length) out += '<span class="pill muted">' + (list(x.earlier).length + 1) + " attempts</span>";
  if (x.trace && x.trace.length) out += '<span class="pill muted">trace</span>';
  return out;
}
function row(state, c, t, mode) {
  var x = t.x, title = t.parts[t.parts.length - 1], path = describeOf(t);
  var name = (mode !== "describe" && path ? '<span class="path">' + esc(path) + " › </span>" : "") + esc(title);
  return '<a class="test" href="' + link({ test: t.key, lv: "all", ls: "", lq: "" }) + '" data-key="' + t.key + '"' + (state.test === t.key ? ' aria-current="true"' : "") + ">" + icon(t.status) +
    '<span class="name">' + name + (mode === "none" ? '<span class="where">' + esc(t.f.file) + "</span>" : "") +
    (x.status === "failed" && x.error ? '<span class="why">' + esc(firstLine(x.error)) + "</span>" : "") + "</span>" +
    pills(c, t) + mini(c, t) + '<span class="time">' + dur(x.seconds) + "</span></a>";
}
var GROUPS = [], FLAT = [], FLAT_SHOWN = 0, ROW_STATE = null;
var CHUNK = 300;
function groupRows(group) {
  var state = ROW_STATE, c = ctx(state.kind), out = [], stack = [];
  if (state.g !== "describe") return group.tests.map(function (t) { return row(state, c, t, "file"); }).join("");
  group.tests.forEach(function (t) {
    var parts = t.parts.slice(0, -1), same = 0;
    while (same < stack.length && same < parts.length && stack[same] === parts[same]) same++;
    while (stack.length > same) { stack.pop(); out.push("</div></details>"); }
    for (var i = same; i < parts.length; i++) {
      stack.push(parts[i]);
      out.push('<details class="desc" open style="--d:' + i + '"><summary>' + esc(parts[i]) + "</summary><div>");
    }
    out.push(row(state, c, t, "describe"));
  });
  while (stack.length) { stack.pop(); out.push("</div></details>"); }
  return out.join("");
}
function fillGroup(details) {
  var holder = details.querySelector("[data-rows]");
  if (!holder || holder.getAttribute("data-filled")) return;
  holder.setAttribute("data-filled", "1");
  holder.innerHTML = groupRows(GROUPS[+details.getAttribute("data-group")]);
}
function moreFlat() {
  var holder = app.querySelector("[data-flat]");
  if (!holder) return;
  var next = FLAT.slice(FLAT_SHOWN, FLAT_SHOWN + CHUNK), c = ctx(ROW_STATE.kind);
  FLAT_SHOWN += next.length;
  holder.insertAdjacentHTML("beforeend", next.map(function (t) { return row(ROW_STATE, c, t, "none"); }).join(""));
  var more = app.querySelector("[data-more]");
  if (more) { more.hidden = FLAT_SHOWN >= FLAT.length; more.textContent = "Show " + Math.min(CHUNK, FLAT.length - FLAT_SHOWN) + " more of " + (FLAT.length - FLAT_SHOWN); }
}
function fileSummary(f) {
  var counts = {};
  list(f.tests).forEach(function (x) { var s = statusOf(x); counts[s] = (counts[s] || 0) + 1; });
  return ["failed", "flaky", "passed", "skipped"].filter(function (s) { return counts[s]; }).map(function (s) {
    return '<span class="status ' + s + '"><span aria-hidden="true">' + STATUS[s].icon + "</span> " + counts[s] + ' <span class="muted">' + STATUS[s].label.toLowerCase() + "</span></span>";
  }).join(" ");
}
function listView(state, c) {
  var items = ordered(state, c);
  ROW_STATE = state;
  var shownFiles = 0, html;
  if (state.g === "none") {
    FLAT = items; FLAT_SHOWN = 0;
    var broken = c.run.results.filter(function (f) { return brokenShown(state, f); });
    html = broken.map(function (f) { return '<div class="broken"><b>' + esc(f.file) + "</b> did not run" + '<pre class="error">' + esc(f.error) + "</pre></div>"; }).join("") +
      (items.length ? '<div class="flat" data-flat></div><button type="button" class="small more" data-more hidden></button>' : "");
    shownFiles = broken.length;
  } else {
    GROUPS = [];
    var byFile = {}, order = [];
    items.forEach(function (t) { if (!byFile[t.fi]) { byFile[t.fi] = []; order.push(t.fi); } byFile[t.fi].push(t); });
    var rank = fileRanks(state, c);
    c.run.results.forEach(function (f, fi) { if (!byFile[fi] && brokenShown(state, f)) { byFile[fi] = []; order.push(fi); } });
    order.sort(function (a, b) { return rank[a] - rank[b]; });
    // Small lists open whole; long ones open only the files with failures.
    var openAll = items.length <= 400;
    html = order.map(function (fi, i) {
      var f = c.run.results[fi], tests = byFile[fi];
      GROUPS.push({ fi: fi, tests: tests });
      var open = openAll || f.error || tests.some(function (t) { return t.status === "failed" || t.status === "flaky"; }) || (i < 3 && !items.some(function (t) { return t.status === "failed"; }));
      return '<details class="file" data-group="' + i + '"' + (open ? " open" : "") + "><summary><span class=\"name\">" + esc(f.file) + "</span>" + fileSummary(f) +
        (f.attempts ? '<span class="pill flaky">ran ' + f.attempts + " times</span>" : "") + '<span class="time">' + dur(f.seconds) + "</span></summary>" +
        (f.error ? '<pre class="error">' + esc(f.error) + "</pre>" : "") + "<div data-rows></div></details>";
    }).join("");
    shownFiles = order.length;
  }
  var filtered = state.s !== "all" || state.q || state["in"];
  var count = filtered ? "Showing " + plural(items.length, "test") + " of " + c.totals.all + (shownFiles ? " in " + plural(shownFiles, "file") : "") : plural(c.totals.all, "test") + " in " + plural(c.run.results.length, "file");
  var none = !items.length && !shownFiles;
  var reset = '<a href="' + link({ s: "all", q: "", "in": "" }) + '">Clear the filters</a>';
  var emptyHtml = !c.tests.length && !c.run.results.length ? empty("This run has no spec files. Add a spec (<code>*.spec.luau</code> for <code>playthrough test</code>, <code>*.e2e.luau</code> for <code>playthrough run</code>) and run again.")
    : empty("No test matches " + (state.q ? "“" + esc(state.q) + "”" : "the filters") + ". " + reset + " or try another search; search covers names, error messages and logs.");
  return { count: count, html: none ? emptyHtml : html };
}
// On a wide screen a third column shows the open test, so picking one keeps the list in place.
function testsView(state, c) {
  var three = wide();
  return '<div class="layout' + (three ? " three" : "") + '"><aside class="side" aria-label="Spec files" data-part="tree">' + treeView(state, c) + "</aside>" +
    '<div class="content">' +
    '<div class="toolbar"><nav class="chip-row" aria-label="Filter by status" data-part="chips">' + chips(state, c) + "</nav>" +
    '<input type="search" data-search placeholder="Search names, errors and logs  ( / )" aria-label="Search names, errors and logs" value="' + esc(state.q) + '">' +
    '<label class="field">Group <select data-set="g">' + [["file", "By file"], ["describe", "By describe block"], ["none", "No groups"]].map(function (o) { return '<option value="' + o[0] + '"' + (state.g === o[0] ? " selected" : "") + ">" + o[1] + "</option>"; }).join("") + "</select></label>" +
    '<label class="field">Sort <select data-set="o">' + [["run", "Run order"], ["status", "Failures first"], ["duration", "Slowest first"], ["name", "Name"]].map(function (o) { return '<option value="' + o[0] + '"' + (state.o === o[0] ? " selected" : "") + ">" + o[1] + "</option>"; }).join("") + "</select></label>" +
    '<span class="buttons"><button type="button" class="small" data-expand="1">Expand all</button><button type="button" class="small" data-expand="0">Collapse all</button></span></div>' +
    '<p class="count muted" data-part="count"></p><div data-part="list"></div></div>' +
    (three ? '<aside class="pane" aria-label="The open test" data-part="detail" tabindex="-1"></aside>' : "") + "</div>";
}
function fillDetail(state, c, fresh) {
  var pane = app.querySelector('[data-part="detail"]');
  if (!pane) return;
  var top = pane.scrollTop;
  if (state.test) pane.innerHTML = testView(state, c, true);
  else {
    pane.innerHTML = '<div class="pane-empty"><p><b>Pick a test</b> to see its error, source, attempts, steps, logs and history here.</p>' +
      '<p class="muted small">Use <kbd>j</kbd> and <kbd>k</kbd> to move through the list and <kbd>Enter</kbd> to open one.</p>' + segments(c.totals) + "</div>";
  }
  pane.scrollTop = fresh ? 0 : top;
  app.querySelectorAll("a.test[aria-current]").forEach(function (a) { a.removeAttribute("aria-current"); });
  var current = state.test && app.querySelector('a.test[data-key="' + state.test + '"]');
  if (current) { current.setAttribute("aria-current", "true"); if (fresh) current.scrollIntoView({ block: "nearest" }); }
  var t = c.byKey[state.test];
  if (t && t.x.trace && t.x.trace.length) wireTrace(t.x);
  drawCharts();
}
function refreshList(state, c, announce) {
  var result = listView(state, c);
  app.querySelector('[data-part="count"]').textContent = result.count;
  app.querySelector('[data-part="list"]').innerHTML = result.html;
  app.querySelector('[data-part="chips"]').innerHTML = chips(state, c);
  app.querySelector('[data-part="tree"]').innerHTML = treeView(state, c);
  app.querySelectorAll("details.file[open]").forEach(fillGroup);
  if (state.g === "none") moreFlat();
  if (announce) say(result.count);
}

// ---------------------------------------------------------------- reading an error
// The matcher messages of Expect.luau and the locator matchers, read back into what was expected
// and what was received.
function parseLine(line) {
  var m;
  if ((m = /^expect\((.*)\)(\.never)?\.(\w+)\((.*)\): got (.*) after ([\d.]+)s$/.exec(line))) {
    return m[2] ? null : { label: m[3] + " on " + m[1], expected: m[4], received: m[5] };
  }
  if ((m = /(?:^|: )((?:\.[^\s:]*)|value): got (.*), expected (.*)$/.exec(line))) {
    return { label: m[1] === "value" ? "" : "at " + m[1], expected: m[3], received: m[2] };
  }
  if ((m = /^expected length (.*), got (.*)$/.exec(line))) return { label: "length", expected: m[1], received: m[2] };
  if ((m = /^expected an error containing (.*), got (.*)$/.exec(line))) return { label: "error message", expected: "containing " + m[1], received: m[2] };
  if ((m = /^expected the mock to have been called (\d+) times, it was called (\d+) times$/.exec(line))) return { label: "calls", expected: m[1], received: m[2] };
  if ((m = /^expected (?:a call|the last call to be|call \d+ to be) with (.*); calls: (.*)$/.exec(line))) return { label: "calls", expected: m[1], received: m[2] };
  if ((m = /^expected (.*) to be (.*), got (.*)$/.exec(line))) return { label: m[1], expected: m[2], received: m[3] };
  if ((m = /^expected (.*) not to /.exec(line))) return null;
  if ((m = /^expected (.*) to be (truthy|falsy|nil)$/.exec(line))) return { label: "", expected: m[2], received: m[1] };
  if ((m = /^expected (.*) to be (.*)$/.exec(line))) return { label: "", expected: m[2], received: m[1] };
  if ((m = /^expected (.*) (>=|<=|>|<) (.*)$/.exec(line))) return { label: "", expected: m[2] + " " + m[3], received: m[1] };
  if ((m = /^expected (.*) to (contain|match) (.*)$/.exec(line))) return { label: "", expected: m[2] + "s " + m[3], received: m[1] };
  return null;
}
var FRAME = /^\s*(?:\[string "(.+?)"\]|([^\s:"][^:"]*?)):(\d+)(?::\s*|\s+|$)(?:function\s+)?(.*)$/;
function parseError(text) {
  var lines = String(text || "").replace(/\r\n/g, "\n").split("\n");
  var out = { message: [], diffs: [], snapshot: null, frames: [] };
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    if (/^snapshot ".*" does not match \(- snapshot, \+ received\):$/.test(line)) {
      out.message.push(line);
      var diff = [];
      for (i++; i < lines.length && /^(  |- |\+ )/.test(lines[i]); i++) diff.push(lines[i]);
      out.snapshot = diff;
      i--;
      continue;
    }
    if (/^stack traceback:?$/i.test(line.trim())) continue;
    var f = FRAME.exec(line);
    if (f && i > 0 && /[\/.]/.test(f[1] || f[2])) {
      out.frames.push({ file: (f[1] || f[2]).replace(/\\/g, "/"), line: +f[3], fn: f[4] });
      continue;
    }
    if (f && i === 0 && /\.luau?$/.test(f[1] || f[2] || "")) out.frames.push({ file: (f[1] || f[2]).replace(/\\/g, "/"), line: +f[3], fn: "" });
    var d = parseLine(line.trim());
    if (d && out.diffs.length < 5) out.diffs.push(d);
    out.message.push(line);
  }
  return out;
}
// Expected and received with the part that differs marked: what they share at each end is plain.
function marked(a, b) {
  var start = 0, end = 0;
  while (start < a.length && start < b.length && a[start] === b[start]) start++;
  while (end < a.length - start && end < b.length - start && a[a.length - 1 - end] === b[b.length - 1 - end]) end++;
  var part = function (s, cls) { return esc(s.slice(0, start)) + (s.length - start - end > 0 ? '<mark class="' + cls + '">' + esc(s.slice(start, s.length - end)) + "</mark>" : "") + esc(s.slice(s.length - end)); };
  return [part(a, "del"), part(b, "ins")];
}
function diffBlock(d) {
  var m = marked(d.expected, d.received);
  return '<div class="diff">' + (d.label ? '<div class="diff-label muted">' + esc(d.label) + "</div>" : "") +
    '<div class="diff-row exp"><span class="sign" aria-hidden="true">−</span><span class="key">Expected</span><code>' + m[0] + "</code></div>" +
    '<div class="diff-row rec"><span class="sign" aria-hidden="true">+</span><span class="key">Received</span><code>' + m[1] + "</code></div></div>";
}
function editorLink(file, line) {
  if (!DATA.root || !/\.luau?$/.test(file) || /^[a-z]+:/i.test(file) || file.indexOf("..") >= 0) return "";
  var path = (DATA.root + "/" + file).replace(/\\/g, "/");
  return '<a class="editor" href="vscode://file/' + esc(encodeURI(path)) + ":" + (line || 1) + '" title="Open in VS Code">Open in editor</a>';
}
function snippetTable(c, file, line) {
  var sn = (c.run.snippets || {})[file + ":" + line];
  if (!sn) return "";
  return '<div class="code-wrap"><table class="code snippet"><tbody>' + list(sn.lines).map(function (text, i) {
    var n = sn.start + i;
    return '<tr class="' + (n === line ? "here" : "") + '"><td class="n">' + n + "</td><td>" + (n === line ? '<span class="sr-only">Failing line: </span>' : "") + esc(text) + "</td></tr>";
  }).join("") + "</tbody></table></div>";
}
function errorBlock(c, t) {
  var e = parseError(t.x.error), out = "";
  out += e.diffs.map(diffBlock).join("");
  if (e.snapshot && e.snapshot.length) {
    out += '<div class="snapdiff" aria-label="Snapshot difference"><div class="diff-label muted">− snapshot · + received</div><pre>' + e.snapshot.map(function (l) {
      var cls = l.charAt(0) === "-" ? "del" : l.charAt(0) === "+" ? "ins" : "";
      return '<span class="' + cls + '">' + esc(l) + "</span>";
    }).join("\n") + "</pre></div>";
  }
  out += '<pre class="error">' + esc(e.message.join("\n").replace(/\s+$/, "")) + "</pre>";
  var where = t.x.line ? t.f.file + ":" + t.x.line : null;
  if (where) out += '<div class="source-head"><span class="mono">' + esc(where) + "</span></div>" + snippetTable(c, t.f.file, t.x.line);
  var frames = e.frames.filter(function (fr) { return fr.file + ":" + fr.line !== where; });
  if (frames.length) {
    out += '<details class="stack"' + (where ? "" : " open") + "><summary>Stack <span class=\"muted\">(" + frames.length + ")</span></summary><ol class=\"frames\">" + frames.map(function (fr, i) {
      var sn = snippetTable(c, fr.file, fr.line);
      return '<li><span class="mono">' + esc(fr.file) + ":" + fr.line + "</span>" + (fr.fn ? ' <span class="muted">' + esc(fr.fn) + "</span>" : "") + editorLink(fr.file, fr.line) +
        (sn ? (i === 0 && !where ? sn : "<details><summary>Source</summary>" + sn + "</details>") : "") + "</li>";
    }).join("") + "</ol></details>";
  }
  return out;
}

// ---------------------------------------------------------------- one test
function rerun(c, t) {
  var quote = function (s) { return '"' + String(s).replace(/(["\\$`])/g, "\\$1") + '"'; };
  return "playthrough " + (c.kind === "unit" ? "test" : "run") + " " + quote(t.f.file) + " --test " + quote(t.x.name);
}
function historyBlock(c, t) {
  var past = pastOf(c, t);
  if (past.length < 2) return section("History", empty("This is the first kept run of this test. Its last results show here after the next run, as long as the report folder is kept."));
  var st = stability(past), sk = streak(past), notes = [];
  if (t.status === "failed") {
    if (sk.all) notes.push("Failed in every one of the " + past.length + " kept runs.");
    else if (sk.n === 1) notes.push("<b>First failed in this run.</b> It " + (past[past.length - 2].status === "missing" ? "was not in the run before." : "passed in the run before."));
    else notes.push("<b>First failed in the run of " + esc(when(sk.since.at)) + "</b>; failing in " + plural(sk.n, "run") + " in a row, this one included.");
  } else if (t.change === "fixed") notes.push("<b>Fixed in this run:</b> it failed in the run before.");
  notes.push("Unstable in " + pct(st.rate) + " of the " + plural(st.seen, "run") + " it ran in (flaky, or the opposite of its run before)" + (st.flaky ? "; passed only on a retry " + plural(st.flaky, "time") : "") + ".");
  if (st.seen > 1) notes.push("Average time " + dur(st.average / 1000) + "; this run " + dur(t.x.seconds) + ".");
  var strip = '<div class="strip" role="list" aria-label="Results of the last ' + past.length + ' runs, oldest first">' + past.map(function (p) {
    var s = STATUS[p.status] || STATUS.missing;
    return '<span role="listitem" class="cell ' + p.status + (p.now ? " now" : "") + '" data-tip="' + esc(when(p.at) + (p.now ? " (this run)" : "") + "\n" + s.label + (p.status !== "missing" ? ", " + dur(p.ms / 1000) : "")) + '" tabindex="0" aria-label="' + esc(when(p.at) + ": " + s.label) + '">' + s.icon + "</span>";
  }).join("") + "</div>";
  var ran = past.filter(function (p) { return p.status !== "missing"; });
  var slowest = Math.max.apply(null, ran.map(function (p) { return p.ms; }).concat([1]));
  var chart = ran.length > 2 ? '<h4>Time per run</h4>' + chartBox(function (W) {
    return barChart(W, ran, ["ms"], { ms: "var(--series)" }, function (r) { return r.ms / 1000; }, slowest / 1000, dur,
      function (r) { return when(r.at) + "\n" + STATUS[r.status].label + ", took " + dur(r.ms / 1000); }, "Time of this test per run", 140);
  }, 140) : "";
  return section("History", strip + '<ul class="notes">' + notes.map(function (n) { return "<li>" + n + "</li>"; }).join("") + "</ul>" + chart);
}
function attemptsBlock(t) {
  var earlier = list(t.x.earlier);
  if (!earlier.length) return "";
  var label = function (s) { return s === "missing" ? '<span class="status failed"><span aria-hidden="true">✗</span> Its file did not run</span>' : badge(s); };
  return section("Attempts", '<ol class="attempts">' + earlier.map(function (a, i) {
    return "<li><b>Attempt " + (i + 1) + "</b> " + label(a.status) + ' <span class="time">' + dur(a.seconds) + "</span>" + (a.error ? "<details><summary>Its error</summary><pre class=\"error\">" + esc(a.error) + "</pre></details>" : "") + "</li>";
  }).join("") + "<li><b>Attempt " + (earlier.length + 1) + ' (last, counted)</b> ' + badge(t.x.status) + ' <span class="time">' + dur(t.x.seconds) + "</span></li></ol>");
}
function stepsBlock(t) {
  var steps = list(t.x.steps);
  if (!steps.length) return "";
  var sum = steps.reduce(function (s, x) { return s + (x.seconds || 0); }, 0), total = Math.max(sum, t.x.seconds || 0) || 1, at = 0;
  var rows = steps.map(function (s) {
    var left = at / total * 100, width = Math.max(0.4, (s.seconds || 0) / total * 100);
    var html = '<div class="wf-row"><span class="wf-name">' + esc(s.name) + '</span><span class="wf-track"><span class="wf-bar" style="left:' + left.toFixed(2) + "%;width:" + Math.min(width, 100 - left).toFixed(2) + '%" tabindex="0" data-tip="' + esc(s.name + "\nStarts at +" + dur(at) + ", takes " + dur(s.seconds)) + '"></span></span><span class="time">' + dur(s.seconds) + "</span></div>";
    at += s.seconds || 0;
    return html;
  }).join("");
  var axis = '<div class="wf-row wf-axis" aria-hidden="true"><span class="wf-name"></span><span class="wf-track"><span style="left:0">0</span><span style="left:50%">' + dur(total / 2) + '</span><span style="right:0">' + dur(total) + '</span></span><span class="time"></span></div>';
  return section("Steps", '<div class="waterfall" role="list" aria-label="Steps, each from its start to its end">' + rows + axis + "</div>" +
    (sum < (t.x.seconds || 0) - 0.05 ? '<p class="muted small">The steps take ' + dur(sum) + " of the test's " + dur(t.x.seconds) + "; the rest is outside any step.</p>" : ""));
}
function logsBlock(state, t) {
  var logs = list(t.x.logs);
  if (!logs.length) return "";
  var levels = { error: 0, warning: 0 }, sources = {};
  logs.forEach(function (l) { levels[l.level] = (levels[l.level] || 0) + 1; sources[l.source] = true; });
  var chip = function (v, label) {
    var n = v === "all" ? logs.length : levels[v] || 0;
    return '<a class="chip ' + (v === "error" ? "failed" : v === "warning" ? "flaky" : "") + '" href="' + link({ lv: v }) + '"' + (state.lv === v ? ' aria-current="true"' : "") + ">" + label + " <b>" + n + "</b></a>";
  };
  var sourceNames = Object.keys(sources).sort();
  var tools = '<div class="toolbar small-gap">' + chip("all", "All") + chip("error", '<span aria-hidden="true">✗</span> Errors') + chip("warning", '<span aria-hidden="true">⚠</span> Warnings') +
    (sourceNames.length > 1 ? '<label class="field">From <select data-set="ls"><option value="">Every source</option>' + sourceNames.map(function (s) { return '<option value="' + esc(s) + '"' + (state.ls === s ? " selected" : "") + ">" + esc(s) + "</option>"; }).join("") + "</select></label>" : "") +
    '<input type="search" data-log-search placeholder="Search the logs" aria-label="Search the logs" value="' + esc(state.lq) + '"></div>';
  return section("What the game logged", tools + '<div data-part="logs">' + logsList(state, logs) + "</div>");
}
function logsList(state, logs) {
  var q = state.lq.toLowerCase();
  var shown = logs.filter(function (l) {
    return (state.lv === "all" || l.level === state.lv) && (!state.ls || l.source === state.ls) && (!q || String(l.message).toLowerCase().indexOf(q) >= 0);
  });
  if (!shown.length) return empty("No log line matches. " + '<a href="' + link({ lv: "all", ls: "", lq: "" }) + '">Show every line</a>.');
  return '<ul class="logs">' + shown.map(function (l) {
    var mark = l.level === "error" ? '<span class="lv error"><span aria-hidden="true">✗</span> error</span>' : '<span class="lv warning"><span aria-hidden="true">⚠</span> ' + esc(l.level) + "</span>";
    return '<li class="' + esc(l.level) + '">' + mark + ' <span class="muted">' + esc(l.source) + (typeof l.at === "number" ? " · +" + l.at.toFixed(2) + "s" : "") + "</span><pre>" + esc(l.message) + "</pre></li>";
  }).join("") + "</ul>" + (shown.length < logs.length ? '<p class="muted small">' + shown.length + " of " + logs.length + " lines shown.</p>" : "");
}
function traceBlock(x) {
  var entries = x.trace;
  return '<div class="trace" data-trace><ol class="commands" aria-label="Commands">' + entries.map(function (e, i) {
    return '<li><button type="button" data-step="' + i + '">' + icon(e.ok ? "passed" : "failed") + ' <span class="muted">+' + e.at.toFixed(2) + "s · client " + esc(e.client) + "</span> " + esc(e.detail) + "</button></li>";
  }).join("") + '</ol><div><div class="controls"><button type="button" class="small" data-move="-1">← Previous</button><button type="button" class="small" data-move="1">Next →</button><span class="muted" data-position></span></div><div data-screen></div></div></div>' +
    (x.traceDropped ? '<p class="muted">… and ' + x.traceDropped + " more commands not kept</p>" : "");
}
function testView(state, c, inPane) {
  var t = c.byKey[state.test];
  var back = inPane ? '<a class="small button" href="' + link({ test: null }) + '" aria-label="Close the test">✕ Close <kbd>Esc</kbd></a>' : '<a class="back" href="' + link({ test: null }) + '">← All tests</a>';
  if (!t) return back + empty("This test is not in the report: the link may be from an older run. " + '<a href="' + link({ test: null }) + '">See every test</a>.');
  var x = t.x, order = ordered(state, c), at = -1;
  for (var i = 0; i < order.length; i++) if (order[i].key === t.key) { at = i; break; }
  var prev = at > 0 ? order[at - 1] : null, next = at >= 0 && at < order.length - 1 ? order[at + 1] : null;
  var pager = '<nav class="pager" aria-label="Other tests">' + (prev ? '<a class="small button" href="' + link({ test: prev.key, lv: "all", ls: "", lq: "" }) + '" data-prev>← Previous <kbd>k</kbd></a>' : "") +
    (at >= 0 ? '<span class="muted">' + (at + 1) + " of " + order.length + "</span>" : "") + (next ? '<a class="small button" href="' + link({ test: next.key, lv: "all", ls: "", lq: "" }) + '" data-next>Next <kbd>j</kbd> →</a>' : "") + "</nav>";
  var cmd = rerun(c, t);
  var actions = '<div class="actions"><button type="button" class="small" data-copy="' + esc(cmd) + '" title="' + esc(cmd) + '">Copy the command to run it again</button>' +
    editorLink(t.f.file, x.line) + (x.trace && DATA.traceFile ? '<a class="small button" href="' + esc(DATA.traceFile) + '">Trace page</a>' : "") + "</div>";
  var crumbs = t.parts.length > 1 ? '<div class="crumbs muted">' + t.parts.slice(0, -1).map(esc).join(" › ") + "</div>" : "";
  return '<div class="detail-top">' + back + pager + "</div>" + crumbs + '<h2 class="test-title">' + esc(t.parts[t.parts.length - 1]) + "</h2>" +
    '<div class="meta">' + badge(t.status) + " " + pills(c, t, true) + ' <span class="muted">· <a href="' + link({ test: null, "in": t.f.file }) + '">' + esc(t.f.file) + "</a>" + (x.line ? ":" + x.line : "") + " · " + dur(x.seconds) +
    (t.f.attempts ? " · its file ran " + t.f.attempts + " times" : "") + "</span></div>" + actions +
    (x.error ? section("Error", errorBlock(c, t)) : "") +
    attemptsBlock(t) +
    (x.snapshot ? section("The player's screen when it failed", "<pre>" + esc(x.snapshot) + "</pre>") : "") +
    (x.trace && x.trace.length ? section("Trace: each command and the screen after it", traceBlock(x)) : "") +
    stepsBlock(t) + logsBlock(state, t) + historyBlock(c, t);
}

// ---------------------------------------------------------------- coverage
// Overview: the totals and their change, the minimums, the trend, the spread of files, the biggest
// gaps and a comparison with an earlier run. Files: a folder tree, a sortable table and, opened
// from it, a file's functions and source with every line marked; beside the table on a wide
// screen, on its own page otherwise. A file's source is read from its own data block only when
// the file is opened.
function ratio(covered, total) { return total ? covered / total * 100 : null; }
function cpct(p) { return p == null ? "–" : pct(p); }
// [coverage] watermarks: below the first is poor, from the second on good.
function cgrade(cov, p) {
  var w = list(cov.watermarks), lo = w[0] == null ? 50 : w[0], hi = w[1] == null ? 80 : w[1];
  return p == null ? "" : p >= hi ? "good" : p >= lo ? "fair" : "poor";
}
function meter(cov, p, label) {
  var g = cgrade(cov, p);
  return '<span class="meter ' + (g || "none") + '" role="img" aria-label="' + esc(cpct(p) + " " + label) + '"><span style="width:' + (p == null ? 0 : p).toFixed(1) + '%"></span></span>';
}
function pts(d) { return d.toFixed(1) + " pts"; }
var COV_DETAILS = null;
function covDetails(kind, file) {
  if (COV_DETAILS === null) {
    var node = document.getElementById("playthrough-coverage");
    try { COV_DETAILS = node ? JSON.parse(node.textContent) : {}; } catch (err) { COV_DETAILS = {}; }
  }
  return (COV_DETAILS[kind] || {})[file];
}
// The run's coverage with what the views share: each file's numbers, the kept runs that measured
// coverage (oldest first, ending with this one) and the one before this.
function covCtx(c) {
  if (c.cov) return c.cov;
  var cov = c.run.coverage, files = list(cov.files), H = (DATA.history || {})[c.kind] || {}, names = list(H.files);
  files.forEach(function (f) {
    f.lp = ratio(f.covered, f.total); f.fp = ratio(f.fc, f.ft); f.bp = ratio(f.bc, f.bt);
    f.full = f.covered === f.total && f.fc === f.ft && f.bc === f.bt;
  });
  var now = { at: c.run.startedAt, l: [cov.covered, cov.total], f: [cov.functionsCovered, cov.functionsTotal], b: [cov.branchesCovered, cov.branchesTotal], files: {}, now: true };
  files.forEach(function (f) { now.files[f.file] = [f.covered, f.total]; });
  var runs = [];
  c.runs.forEach(function (r, i) {
    if (!r.c || i === c.cur) return;
    runs.push({ at: r.at, l: list(r.c.l), f: list(r.c.f), b: list(r.c.b), n: list(r.c.n), files: null });
  });
  runs.push(now);
  var k = { c: c, cov: cov, files: files, runs: runs, names: names, before: runs.length > 1 ? runs[runs.length - 2] : null, now: now };
  c.cov = k;
  return k;
}
// An earlier run's files as file -> [covered, total], unpacked when first needed.
function runFiles(k, r) {
  if (r.files) return r.files;
  r.files = {};
  k.names.forEach(function (name, i) { if (r.n[i * 2] >= 0) r.files[name] = [r.n[i * 2], r.n[i * 2 + 1]]; });
  return r.files;
}
function covMetric(r, key) { var pair = list(r[key]); return ratio(pair[0] || 0, pair[1] || 0); }
// The file a minimum or the low watermark counts as below: [coverage] perFile, else lines, else the low watermark.
function covFloor(cov) {
  var m = cov.minimums || {};
  if (m.perFile > 0) return [m.perFile, "perFile"];
  if (cov.threshold > 0) return [cov.threshold, "lines"];
  return [list(cov.watermarks)[0] == null ? 50 : list(cov.watermarks)[0], "watermark"];
}

// ---- overview
function covKpis(k) {
  var cov = k.cov, b = k.before;
  var tile = function (label, key, covered, total, unit, hero) {
    var p = ratio(covered, total), was = b ? covMetric(b, key) : null;
    return '<div class="kpi' + (hero ? " hero" : "") + '"><div class="label">' + label + '</div><div class="value ' + cgrade(cov, p) + '">' + cpct(p) + "</div>" + meter(cov, p, unit) +
      '<div class="sub">' + (p != null && was != null ? delta(p, was, true, pts) + " " : "") + '<span class="muted">' + (total ? covered + " of " + total + " " + unit : "none to measure") + "</span></div></div>";
  };
  var floor = covFloor(cov), below = k.files.filter(function (f) { return f.lp != null && f.lp + 1e-9 < floor[0]; }).length;
  var full = k.files.filter(function (f) { return f.full; }).length;
  var filesTile = cov.html ? '<div class="kpi"><div class="label">Files</div><div class="value">' + k.files.length + '</div><div class="sub"><span class="muted">' + full + " fully covered</span></div>" +
    '<div class="sub">' + (below ? '<a href="' + link({ cv: "files", co: "lines", cq: "", cin: "" }) + '">' + plural(below, "file") + " below " + floor[0] + "%</a>" : '<span class="muted">none below ' + floor[0] + "%</span>") + "</div></div>" : "";
  return '<section class="panel c-12" aria-label="Coverage of this run"><div class="kpis cov-kpis">' +
    tile("Lines", "l", cov.covered, cov.total, "lines run", true) + tile("Functions", "f", cov.functionsCovered, cov.functionsTotal, "functions called") +
    tile("Branches", "b", cov.branchesCovered, cov.branchesTotal, "branch arms taken") + filesTile + "</div>" + covMinimums(k, below, floor) +
    (b ? "" : '<p class="changes muted">The change since the last run shows from the next run with <code>--coverage</code>, as long as the report folder is kept.</p>') + "</section>";
}
// The [coverage] minimums and whether the run met each.
function covMinimums(k, below, floor) {
  var cov = k.cov, m = cov.minimums || {}, out = [];
  var check = function (name, p, min, setting) {
    if (!(min > 0)) return;
    var ok = (p == null ? 100 : p) + 1e-9 >= min;
    out.push('<span class="chip ' + (ok ? "passed" : "failed") + '"><span aria-hidden="true">' + (ok ? "✓" : "✗") + "</span> " + name + " " + cpct(p) + (ok ? " meets " : " is below ") + min + '% <span class="muted">' + setting + "</span></span>");
  };
  check("Lines", cov.percent, cov.threshold, "lines");
  check("Functions", ratio(cov.functionsCovered, cov.functionsTotal), m.functions, "functions");
  check("Branches", ratio(cov.branchesCovered, cov.branchesTotal), m.branches, "branches");
  if (m.perFile > 0) {
    out.push('<span class="chip ' + (below ? "failed" : "passed") + '"><span aria-hidden="true">' + (below ? "✗" : "✓") + "</span> " + (below ? plural(below, "file") + " below " : "Every file reaches ") + m.perFile + '% <span class="muted">perFile</span></span>');
  }
  if (!out.length) return '<p class="changes muted">No minimums are set, so coverage never fails the run. Set them under <code>[coverage]</code> in playthrough.toml.</p>';
  var failed = out.some(function (h) { return h.indexOf("chip failed") >= 0; });
  return '<div class="changes"><span class="status ' + (failed ? "failed" : "passed") + '"><span aria-hidden="true">' + (failed ? "✗" : "✓") + "</span> " + (failed ? "Below the minimums" : "Meets the minimums") + "</span>" + out.join("") + "</div>";
}
var COV_SERIES = [{ k: "l", cls: "s1", name: "Lines" }, { k: "f", cls: "s2", name: "Functions" }, { k: "b", cls: "s3", name: "Branches" }];
function covTrendCard(k, span) {
  if (k.runs.length < 2) return card(span, "Trend", empty("The trend starts with the second run with <code>--coverage</code>. Keep the report folder between runs, in CI too; [coverage] history runs are kept."));
  var points = k.runs.map(function (r) {
    var p = { at: r.at };
    COV_SERIES.forEach(function (s) { p[s.k] = covMetric(r, s.k); });
    p.tip = when(r.at) + (r.now ? " (this run)" : "") + "\n" + COV_SERIES.map(function (s) { return s.name + ": " + cpct(p[s.k]) + " (" + list(r[s.k])[0] + "/" + list(r[s.k])[1] + ")"; }).join("\n");
    return p;
  });
  var legend = '<div class="legend">' + COV_SERIES.map(function (s) { return '<span style="--swatch:var(--' + (s.cls === "s1" ? "series" : s.cls === "s2" ? "series-2" : "series-3") + ')">' + s.name + "</span>"; }).join("") + "</div>";
  var table = '<details class="as-table"><summary>Show as a table</summary><div class="scroll-x"><table class="list"><thead><tr><th>Run</th>' + COV_SERIES.map(function (s) { return '<th class="num">' + s.name + "</th>"; }).join("") + "</tr></thead><tbody>" +
    points.slice().reverse().map(function (p, i) { return "<tr" + (i === 0 ? ' class="now"' : "") + "><td>" + esc(when(p.at)) + "</td>" + COV_SERIES.map(function (s) { return '<td class="num">' + cpct(p[s.k]) + "</td>"; }).join("") + "</tr>"; }).join("") + "</tbody></table></div></details>";
  return card(span, "Trend", legend + chartBox(function (W) { return lineChart(W, points, 0, 100, function (v) { return Math.round(v) + "%"; }, "Coverage per run: lines, functions and branches", COV_SERIES); }, 200) + table,
    '<span class="muted small">' + plural(k.runs.length, "run") + "</span>");
}
// How many files fall in each tenth of line coverage, each bar's files on hover.
function covSpreadCard(k, span) {
  var bins = [], names = [];
  for (var i = 0; i < 10; i++) { bins.push(0); names.push([]); }
  k.files.forEach(function (f) { if (f.lp == null) return; var at = Math.min(9, Math.floor(f.lp / 10)); bins[at]++; names[at].push(f.file); });
  var most = Math.max.apply(null, bins.concat([1]));
  most = Math.ceil(most / 2) * 2;
  return card(span, "Files by line coverage", chartBox(function (W) {
    var H = 200, L = 44, T = 8, B = 22, band = (W - L - 8) / 10, bw = Math.min(band - 2, 28);
    var y = function (v) { return T + (H - T - B) * (1 - v / most); };
    var out = '<svg class="chart" viewBox="0 0 ' + W + " " + H + '" role="img" aria-label="Files by line coverage, in tenths">' + frame(W, H, 0, most, function (v) { return String(Math.round(v)); });
    bins.forEach(function (n, at) {
      var x = L + band * at + (band - bw) / 2, label = at * 10 + "–" + (at === 9 ? 100 : at * 10 + 9) + "%";
      if (n) out += '<path class="bar" d="' + topRounded(x, y(n), bw, H - B - y(n), 4) + '"></path>';
      if (at % 2 === 0) out += '<text x="' + (L + band * at) + '" y="' + (H - 6) + '" text-anchor="middle">' + at * 10 + "%</text>";
      var tipText = label + ": " + plural(n, "file") + (n ? "\n" + names[at].slice(0, 8).join("\n") + (n > 8 ? "\n… and " + (n - 8) + " more" : "") : "");
      out += '<rect class="hit" tabindex="0" x="' + (L + band * at) + '" y="' + T + '" width="' + band + '" height="' + (H - T - B) + '" data-tip="' + esc(tipText) + '" aria-label="' + esc(label + ": " + plural(n, "file")) + '"></rect>';
    });
    return out + '<text x="' + (W - 8) + '" y="' + (H - 6) + '" text-anchor="end">100%</text></svg>';
  }, 200));
}
function fileHref(file) { return link({ view: "coverage", cv: "files", file: file }); }
function covGapsCard(k, span) {
  var gaps = k.files.filter(function (f) { return f.unrun > 0; }).sort(function (a, b) { return b.unrun - a.unrun || (a.file < b.file ? -1 : 1); });
  var body = rows(gaps.slice(0, 10), function (f) {
    return '<li><span class="grow"><a href="' + fileHref(f.file) + '">' + esc(f.file) + '</a><span class="sub mono">' + esc(f.ranges) + '</span></span><span class="num">' + plural(f.unrun, "line") + ' <span class="' + cgrade(k.cov, f.lp) + '">' + cpct(f.lp) + "</span></span></li>";
  }, '<span class="good">✓</span> Every measured line ran.');
  return card(span, "Biggest gaps", body, gaps.length > 10 ? headLink(link({ cv: "files", co: "-unrun", cq: "", cin: "" }), "All " + gaps.length) : "");
}
function covCompareCard(state, k) {
  var earlier = k.runs.slice(0, -1);
  if (!earlier.length) return card("c-6", "Compare with an earlier run", empty("There is no earlier run with coverage to compare with yet."));
  var then = earlier[earlier.length - 1];
  earlier.forEach(function (r) { if (String(r.at) === state.ccmp) then = r; });
  var select = '<label class="field">With <select data-set="ccmp" aria-label="The earlier run to compare with">' + earlier.slice().reverse().map(function (r) {
    return '<option value="' + r.at + '"' + (r === then ? " selected" : "") + ">" + esc(short(r.at)) + " · lines " + cpct(covMetric(r, "l")) + "</option>";
  }).join("") + "</select></label>";
  var table = '<table class="list compare"><thead><tr><th></th><th class="num">Then</th><th class="num">Now</th><th class="num">Change</th></tr></thead><tbody>' + COV_SERIES.map(function (s) {
    var a = covMetric(then, s.k), b = covMetric(k.now, s.k);
    return "<tr><td>" + s.name + '</td><td class="num">' + cpct(a) + '</td><td class="num">' + cpct(b) + '</td><td class="num">' + (a != null && b != null ? delta(b, a, true, pts) : "") + "</td></tr>";
  }).join("") + "</tbody></table>";
  var old = runFiles(k, then), down = [], up = [], added = [], removed = [];
  k.files.forEach(function (f) {
    var was = old[f.file];
    if (!was) { if (k.cov.html) added.push(f); return; }
    var a = ratio(was[0], was[1]);
    if (a != null && f.lp != null && Math.abs(f.lp - a) >= 0.05) (f.lp < a ? down : up).push({ f: f, a: a });
  });
  Object.keys(old).forEach(function (file) { if (!k.now.files[file] && k.cov.html) removed.push(file); });
  down.sort(function (p, q) { return (p.f.lp - p.a) - (q.f.lp - q.a); });
  up.sort(function (p, q) { return (q.f.lp - q.a) - (p.f.lp - p.a); });
  var part = function (title, items, render) {
    if (!items.length) return "";
    return "<h4>" + title + ' <span class="muted">(' + items.length + ')</span></h4><ul class="rows">' + items.slice(0, 20).map(render).join("") +
      (items.length > 20 ? '<li class="muted">… and ' + (items.length - 20) + " more</li>" : "") + "</ul>";
  };
  var moved = function (o) { return '<li><span class="grow"><a href="' + fileHref(o.f.file) + '">' + esc(o.f.file) + '</a></span><span class="num">' + cpct(o.a) + " → " + cpct(o.f.lp) + " " + delta(o.f.lp, o.a, true, pts) + "</span></li>"; };
  var body = part("Went down", down, moved) + part("Went up", up, moved) +
    part("New files", added, function (f) { return '<li><span class="grow"><a href="' + fileHref(f.file) + '">' + esc(f.file) + '</a></span><span class="num">' + cpct(f.lp) + "</span></li>"; }) +
    part("No longer measured", removed, function (file) { return '<li><span class="grow muted">' + esc(file) + "</span></li>"; });
  return card("c-6", "Compare with an earlier run", table + (body || '<p class="none">No file changed its line coverage.</p>'), select);
}
function covOverview(state, k) {
  if (!k.cov.html) {
    return grid(covKpis(k) + covTrendCard(k, "c-12") + card("c-12", "Files", '<p class="none">The files are not in this report: <code>formats</code> under <code>[coverage]</code> in playthrough.toml leaves out <code>"html"</code>. Add it to see each file, its source and its lines not run here.</p>'));
  }
  // Until there is a trend to draw, the spread and the gaps lead and the empty cards sit below.
  if (k.runs.length < 2) return grid(covKpis(k) + covSpreadCard(k, "c-6") + covGapsCard(k, "c-6") + covTrendCard(k, "c-6") + covCompareCard(state, k));
  return grid(covKpis(k) + covTrendCard(k, "c-8") + covSpreadCard(k, "c-4") + covGapsCard(k, "c-6") + covCompareCard(state, k));
}

// ---- files
var COV_SORTS = { name: ["File", 1], lines: ["Lines", 1], functions: ["Functions", 1], branches: ["Branches", 1], unrun: ["Not run", -1] };
function covOrdered(state, k) {
  var q = state.cq.toLowerCase(), key = state.co.replace(/^-/, ""), dir = state.co.charAt(0) === "-" ? -1 : 1;
  if (!COV_SORTS[key]) { key = "lines"; dir = 1; }
  var value = { lines: "lp", functions: "fp", branches: "bp", unrun: "unrun" }[key];
  return k.files.filter(function (f) { return (!q || f.file.toLowerCase().indexOf(q) >= 0) && inFolder({ "in": state.cin }, f.file); }).sort(function (a, b) {
    // Files with nothing to measure sort after the rest either way.
    var x = value ? a[value] : null, y = value ? b[value] : null;
    if (value && (x == null) !== (y == null)) return x == null ? 1 : -1;
    var order = value ? (x - y) * dir : 0;
    return order || (value ? 0 : (a.file < b.file ? -dir : dir)) || (a.file < b.file ? -1 : 1);
  });
}
function covTree(state, k) {
  var root = { name: "", path: "", folders: {}, files: [], c: 0, t: 0 };
  k.files.forEach(function (f) {
    var segs = f.file.split("/"), node = root;
    root.c += f.covered; root.t += f.total;
    for (var i = 0; i < segs.length - 1; i++) {
      node = node.folders[segs[i]] || (node.folders[segs[i]] = { name: segs[i], path: segs.slice(0, i + 1).join("/"), folders: {}, files: [], c: 0, t: 0 });
      node.c += f.covered; node.t += f.total;
    }
    node.files.push({ name: segs[segs.length - 1], path: f.file, c: f.covered, t: f.total });
  });
  var out = [];
  function item(node, depth, isFolder) {
    var current = state.cin === node.path, p = ratio(node.c, node.t);
    out.push('<li><a href="' + link({ cin: current && node.path ? "" : node.path, file: isFolder || !node.path ? state.file : node.path }) + '" style="--d:' + depth + '"' + (current ? ' aria-current="true"' : "") + (isFolder ? ' class="folder"' : "") + ">" +
      '<span class="label" title="' + esc(node.path || "All files") + '">' + esc(node.name || "All files") + (isFolder && node.name ? "/" : "") + '</span><span class="n ' + cgrade(k.cov, p) + '">' + cpct(p) + "</span></a></li>");
  }
  function walk(node, depth) {
    Object.keys(node.folders).sort().forEach(function (key) {
      var child = node.folders[key], name = child.name;
      while (!child.files.length && Object.keys(child.folders).length === 1) { child = child.folders[Object.keys(child.folders)[0]]; name += "/" + child.name; }
      item({ name: name, path: child.path, c: child.c, t: child.t }, depth, true);
      walk(child, depth + 1);
    });
    node.files.slice().sort(function (a, b) { return a.name.localeCompare(b.name); }).forEach(function (file) { item(file, depth, false); });
  }
  item(root, 0, true);
  walk(root, 0);
  return '<h2 class="aside-title">Folders</h2><ul class="tree-list">' + out.join("") + "</ul>";
}
function covCell(k, p, covered, total) {
  return '<td class="num"><span class="pv ' + cgrade(k.cov, p) + '">' + cpct(p) + '</span><span class="sub">' + (total ? covered + "/" + total : "none") + "</span></td>";
}
function covTable(state, k, items) {
  var key = state.co.replace(/^-/, ""), dir = state.co.charAt(0) === "-" ? "descending" : "ascending";
  var head = function (name, cls) {
    return '<th class="' + (cls || "") + '"' + (key === name ? ' aria-sort="' + dir + '"' : "") + '><button type="button" data-sort="' + name + '">' + COV_SORTS[name][0] + "</button></th>";
  };
  if (!items.length) return empty("No file matches " + (state.cq ? "“" + esc(state.cq) + "”" : "the filters") + '. <a href="' + link({ cq: "", cin: "" }) + '">Show every file</a>.');
  return '<div class="scroll-x"><table class="list cov"><thead><tr>' + head("name") + head("lines", "num") + head("functions", "num") + head("branches", "num") + head("unrun", "num") + '<th class="col-ranges">Lines not run</th></tr></thead><tbody>' +
    items.map(function (f) {
      var at = f.file.lastIndexOf("/");
      return '<tr data-file="' + esc(f.file) + '"' + (state.file === f.file ? ' aria-current="true"' : "") + '><td class="name"><a class="cov-file" href="' + fileHref(f.file) + '">' + esc(f.file.slice(at + 1)) + "</a>" +
        (at > 0 ? '<span class="sub">' + esc(f.file.slice(0, at)) + "</span>" : "") + "</td>" +
        '<td class="num"><span class="cell-meter">' + meter(k.cov, f.lp, "of lines run") + '<span class="pv ' + cgrade(k.cov, f.lp) + '">' + cpct(f.lp) + '</span></span><span class="sub">' + (f.total ? f.covered + "/" + f.total : "none") + "</span></td>" +
        covCell(k, f.fp, f.fc, f.ft) + covCell(k, f.bp, f.bc, f.bt) + '<td class="num">' + (f.unrun ? f.unrun : '<span class="good" aria-label="none">✓</span>') + "</td>" +
        '<td class="col-ranges"><span class="ranges mono" title="' + esc(f.ranges) + '">' + esc(f.ranges) + "</span></td></tr>";
    }).join("") + "</tbody></table></div>";
}
function covListParts(state, k) {
  var items = covOrdered(state, k), filtered = state.cq || state.cin;
  return { items: items, count: filtered ? "Showing " + plural(items.length, "file") + " of " + k.files.length : plural(k.files.length, "file") + ", worst first" };
}
function covRefreshList(state, c, announce) {
  var k = covCtx(c), parts = covListParts(state, k);
  var count = app.querySelector('[data-part="cov-count"]'), holder = app.querySelector('[data-part="cov-list"]'), tree = app.querySelector('[data-part="cov-tree"]');
  if (!holder) return;
  count.textContent = state.co === "lines" ? parts.count : parts.count.replace(", worst first", "");
  holder.innerHTML = covTable(state, k, parts.items);
  tree.innerHTML = covTree(state, k);
  if (announce) say(count.textContent);
}
function covFiles(state, k) {
  var three = wide();
  return '<div class="layout cov' + (three ? " three" : "") + '"><aside class="side" aria-label="Folders" data-part="cov-tree">' + covTree(state, k) + "</aside>" +
    '<div class="content"><div class="toolbar"><input type="search" data-search="cq" placeholder="Filter files  ( / )" aria-label="Filter files by path" value="' + esc(state.cq) + '">' +
    '<label class="field">Sort <select data-set="co">' + [["lines", "Lines, worst first"], ["-unrun", "Most lines not run"], ["functions", "Functions, worst first"], ["branches", "Branches, worst first"], ["name", "Name"]].map(function (o) {
      return '<option value="' + o[0] + '"' + (state.co === o[0] ? " selected" : "") + ">" + o[1] + "</option>";
    }).join("") + (["lines", "-unrun", "functions", "branches", "name"].indexOf(state.co) < 0 ? '<option value="' + esc(state.co) + '" selected>By the table</option>' : "") + "</select></label>" + covKey(k) + "</div>" +
    '<p class="count muted" data-part="cov-count"></p><div class="panel flush" data-part="cov-list"></div></div>' +
    (three ? '<aside class="pane" aria-label="The open file" data-part="cov-detail" tabindex="-1"></aside>' : "") + "</div>";
}
// What the colours mean, from [coverage] watermarks.
function covKey(k) {
  var w = list(k.cov.watermarks), lo = w[0] == null ? 50 : w[0], hi = w[1] == null ? 80 : w[1];
  return '<span class="cov-key small"><span class="poor">below ' + lo + '%</span> <span class="fair">' + lo + "–" + hi + '%</span> <span class="good">' + hi + "%+</span></span>";
}
function fillCovDetail(state, c, fresh) {
  var pane = app.querySelector('[data-part="cov-detail"]');
  if (!pane) return;
  var top = pane.scrollTop, k = covCtx(c);
  pane.innerHTML = state.file ? covFileView(state, k, true) : '<div class="pane-empty"><p><b>Pick a file</b> to see its source here, each line marked run or not run, with its functions and branches.</p>' +
    '<p class="muted small">Use <kbd>j</kbd> and <kbd>k</kbd> to move through the list, and in a file <kbd>n</kbd> and <kbd>p</kbd> to step through the lines not run.</p></div>';
  pane.scrollTop = fresh ? 0 : top;
  app.querySelectorAll("table.cov tr[aria-current]").forEach(function (tr) { tr.removeAttribute("aria-current"); });
  var row = state.file && app.querySelector('table.cov tr[data-file="' + (window.CSS && CSS.escape ? CSS.escape(state.file) : state.file) + '"]');
  if (row) { row.setAttribute("aria-current", "true"); if (fresh) row.scrollIntoView({ block: "nearest" }); }
  JUMP = -1;
}

// ---- one file
var LUAU_KEYWORDS = /^(and|break|continue|do|else|elseif|end|export|false|for|function|if|in|local|nil|not|or|repeat|return|then|true|type|typeof|until|while)$/;
var LUAU_TOKEN = /(--\[(=*)\[[\s\S]*?\]\2\]|--[^\n]*)|(\[(=*)\[[\s\S]*?\]\4\]|"(?:[^"\\\n]|\\[\s\S])*"|'(?:[^'\\\n]|\\[\s\S])*'|`(?:[^`\\]|\\[\s\S])*`)|(\b0[xX][\dA-Fa-f_]+\b|\b0[bB][01_]+\b|(?:\b\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:[eE][+-]?\d+)?\b)|([A-Za-z_]\w*)(?=(\s*\()?)/g;
// Source as highlighted HTML, one string per line; a token that spans lines is closed and reopened.
function highlight(source) {
  var lines = [""], at = 0, m;
  var put = function (text, cls) {
    text.split("\n").forEach(function (piece, i) {
      if (i > 0) lines.push("");
      if (piece) lines[lines.length - 1] += cls ? '<span class="t-' + cls + '">' + esc(piece) + "</span>" : esc(piece);
    });
  };
  LUAU_TOKEN.lastIndex = 0;
  while ((m = LUAU_TOKEN.exec(source))) {
    if (m.index > at) put(source.slice(at, m.index));
    var cls = m[1] ? "cm" : m[3] ? "str" : m[5] ? "num" : LUAU_KEYWORDS.test(m[6]) ? "kw" : m[7] ? "fn" : "";
    put(m[0], cls);
    at = m.index + m[0].length;
    if (!m[0].length) LUAU_TOKEN.lastIndex++;
  }
  put(source.slice(at));
  return lines;
}
var JUMP = -1;
function covFileView(state, k, inPane) {
  var f = k.files.filter(function (x) { return x.file === state.file; })[0], d = f && covDetails(k.c.kind, f.file);
  var back = inPane ? '<a class="small button" href="' + link({ file: null }) + '" aria-label="Close the file">✕ Close <kbd>Esc</kbd></a>' : '<a class="back" href="' + link({ file: null }) + '">← All files</a>';
  if (!f || !d) return back + empty("This file is not in the report: the link may be from an older run. " + '<a href="' + link({ file: null }) + '">See every file</a>.');
  var order = covOrdered(state, k), at = -1;
  for (var i = 0; i < order.length; i++) if (order[i].file === f.file) { at = i; break; }
  var prev = at > 0 ? order[at - 1] : null, next = at >= 0 && at < order.length - 1 ? order[at + 1] : null;
  var pager = '<nav class="pager" aria-label="Other files">' + (prev ? '<a class="small button" href="' + link({ file: prev.file }) + '" data-prev>← Previous <kbd>k</kbd></a>' : "") +
    (at >= 0 ? '<span class="muted">' + (at + 1) + " of " + order.length + "</span>" : "") + (next ? '<a class="small button" href="' + link({ file: next.file }) + '" data-next>Next <kbd>j</kbd> →</a>' : "") + "</nav>";
  var slash = f.file.lastIndexOf("/");
  var counts = {}, c = list(d.c);
  for (var j = 0; j + 1 < c.length; j += 2) counts[c[j]] = c[j + 1];
  var arms = {};
  list(d.b).forEach(function (b) { (arms[b[0]] = arms[b[0]] || []).push(b); });
  var source = String(d.s || "").replace(/\r\n/g, "\n"), lines = highlight(source);
  // The ranges not run: a run of statement lines not run, or run with an arm never taken.
  var ranges = [], open = null;
  Object.keys(counts).map(Number).sort(function (a, b) { return a - b; }).forEach(function (n) {
    var bad = counts[n] === 0 || list(arms[n]).some(function (b) { return b[2] === 0; });
    if (bad && !open) { open = [n, n]; ranges.push(open); } else if (bad) open[1] = n; else open = null;
  });
  var tiles = '<div class="kpis file-kpis">' + [["Lines", f.lp, f.covered, f.total, "lines run"], ["Functions", f.fp, f.fc, f.ft, "functions called"], ["Branches", f.bp, f.bc, f.bt, "branch arms taken"]].map(function (t) {
    return '<div class="kpi"><div class="label">' + t[0] + '</div><div class="value ' + cgrade(k.cov, t[1]) + '">' + cpct(t[1]) + "</div>" + meter(k.cov, t[1], t[4]) + '<div class="sub muted">' + (t[3] ? t[2] + " of " + t[3] : "none to measure") + "</div></div>";
  }).join("") + "</div>";
  var fns = list(d.f).slice().sort(function (a, b) { return (a.calls > 0) - (b.calls > 0) || a.line - b.line; });
  var uncalled = fns.filter(function (fn) { return !fn.calls; }).length;
  var functions = fns.length ? '<details class="block fns"' + (uncalled && fns.length <= 12 ? " open" : "") + '><summary><h3>Functions</h3> <span class="muted">' + (fns.length - uncalled) + " of " + fns.length + " called</span></summary>" +
    '<table class="list"><thead><tr><th>Function</th><th class="num">Line</th><th class="num">Calls</th></tr></thead><tbody>' + fns.map(function (fn) {
      return '<tr><td><a class="mono" href="#" data-line="' + fn.line + '">' + esc(fn.name) + '</a></td><td class="num">' + fn.line + '</td><td class="num">' + (fn.calls ? fn.calls + "×" : '<span class="poor">never called</span>') + "</td></tr>";
    }).join("") + "</tbody></table></details>" : "";
  var tools = '<div class="src-tools"><span class="muted">' + (f.unrun ? plural(f.unrun, "line") + " not run" : "Every line ran") + (ranges.length ? ", " + plural(ranges.length, "place") + " to look at" : "") + "</span>" +
    (ranges.length ? '<button type="button" class="small" data-jump="-1" title="Previous lines not run (p)">↑ Previous <kbd>p</kbd></button><button type="button" class="small" data-jump="1" title="Next lines not run (n)">↓ Next <kbd>n</kbd></button>' : "") +
    '<span class="legend"><span style="--swatch:var(--hit)">run</span><span style="--swatch:var(--miss)">not run</span><span style="--swatch:var(--part)">a branch arm never taken</span></span></div>';
  var code = lines.map(function (html, i) {
    var n = i + 1, has = Object.prototype.hasOwnProperty.call(counts, n), hits = counts[n], here = list(arms[n]);
    var missed = here.filter(function (b) { return b[2] === 0; }).length;
    var cls = !has ? "" : hits === 0 ? "miss" : missed ? "part" : "hit";
    var mark = here.length ? '<span class="arm' + (missed ? "" : " ok") + '" tabindex="0" data-tip="' + esc(here.map(function (b) { return "arm " + b[1] + ": " + (b[2] ? "taken " + b[2] + "×" : "never taken"); }).join("\n")) + '">' + (here.length - missed) + "/" + here.length + "</span>" : "";
    var count = !has ? "" : hits === 0 ? '<span class="sr-only">not run</span><b class="poor" aria-hidden="true">0×</b>' : hits + "×";
    return '<tr id="L' + n + '"' + (cls ? ' class="' + cls + '"' : "") + '><td class="n">' + n + '</td><td class="c">' + count + '</td><td class="b">' + mark + "</td><td>" + html + "</td></tr>";
  }).join("");
  RANGES = ranges;
  return '<div class="detail-top">' + back + pager + "</div>" + (slash > 0 ? '<div class="crumbs muted">' + esc(f.file.slice(0, slash)) + "</div>" : "") +
    '<h2 class="test-title">' + esc(f.file.slice(slash + 1)) + "</h2>" + '<div class="actions">' + editorLink(f.file, ranges.length ? ranges[0][0] : 1) + "</div>" + tiles + functions +
    section("Source", tools + (source ? '<div class="code-wrap"><table class="code cov-code"><tbody>' + code + "</tbody></table></div>" : empty("The source of this file was not kept.")));
}
var RANGES = [];
// Centres a source line: inside the pane when the file is open in one, so the page stays put.
function reveal(row) {
  var pane = row.closest(".pane");
  if (pane) pane.scrollTop += row.getBoundingClientRect().top - pane.getBoundingClientRect().top - pane.clientHeight / 2;
  else row.scrollIntoView({ block: "center" });
}
// Steps to the next or previous range not run, from the one last reached.
function jump(step) {
  if (!RANGES.length) return;
  JUMP = JUMP < 0 ? (step > 0 ? 0 : RANGES.length - 1) : (JUMP + step + RANGES.length) % RANGES.length;
  var r = RANGES[JUMP], row = document.getElementById("L" + r[0]);
  if (!row) return;
  app.querySelectorAll("tr.at").forEach(function (tr) { tr.classList.remove("at"); });
  for (var n = r[0]; n <= r[1]; n++) { var tr = document.getElementById("L" + n); if (tr) tr.classList.add("at"); }
  reveal(row);
  say("Not run " + (JUMP + 1) + " of " + RANGES.length + ": line" + (r[0] === r[1] ? " " + r[0] : "s " + r[0] + " to " + r[1]));
}
function coverageView(state, c) {
  var k = covCtx(c), onFile = state.cv === "files" && state.file && !wide();
  var tabs = k.cov.html ? '<nav class="kinds sub" aria-label="Coverage pages">' + [["overview", "Overview"], ["files", "Files <span class=\"tab-n\">" + k.files.length + "</span>"]].map(function (p) {
    return '<a href="' + link({ cv: p[0] }) + '"' + (state.cv === p[0] ? ' aria-current="page"' : "") + ">" + p[1] + "</a>";
  }).join("") + "</nav>" : "";
  if (state.cv === "files" && k.cov.html) return tabs + (onFile ? '<div class="panel">' + covFileView(state, k, false) + "</div>" : covFiles(state, k));
  return tabs + covOverview(state, k);
}

// ---------------------------------------------------------------- charts
// A chart's frame: the y scale from `min` to `max`, with recessive grid lines and labels.
function frame(width, height, min, max, format) {
  var out = "";
  [0, 0.5, 1].forEach(function (f) {
    var y = 8 + (height - 30) * (1 - f);
    out += '<line class="grid" x1="44" x2="' + (width - 8) + '" y1="' + y + '" y2="' + y + '"></line><text x="38" y="' + (y + 4) + '" text-anchor="end">' + esc(format(min + (max - min) * f)) + "</text>";
  });
  return out;
}
function topRounded(x, y, w, h, r) {
  r = Math.min(r, w / 2, h);
  return "M" + x + "," + (y + h) + "V" + (y + r) + "Q" + x + "," + y + " " + (x + r) + "," + y + "H" + (x + w - r) + "Q" + (x + w) + "," + y + " " + (x + w) + "," + (y + r) + "V" + (y + h) + "Z";
}
// Charts are drawn at their box's width, so they fill their card with text at its real size, and
// again when the window changes size. chartBox() keeps the drawing for drawCharts() to run.
var CHARTS = [];
function chartBox(draw, height) {
  CHARTS.push(draw);
  return '<div class="chart-box" data-chart="' + (CHARTS.length - 1) + '" style="min-height:' + height + 'px"></div>';
}
function drawCharts() {
  LINES = [];
  app.querySelectorAll("[data-chart]").forEach(function (box) {
    var draw = CHARTS[+box.getAttribute("data-chart")];
    if (draw) box.innerHTML = draw(Math.max(240, Math.floor(box.clientWidth)));
  });
  wireLines();
}
function clock(t) { return new Date(t * 1000).toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" }); }
// Bars per run, each stacked from `keys` (bottom first); `tipOf` is the hover text of a run.
function barChart(W, runs, keys, colors, valueOf, max, format, tipOf, label, height) {
  var H = height || 200, plotW = W - 44 - 8, plotH = H - 30;
  var band = plotW / Math.max(runs.length, 1), bw = Math.max(3, Math.min(24, band * 0.7));
  var y = function (v) { return 8 + plotH * (1 - v / max); };
  var every = Math.ceil(runs.length / Math.max(2, Math.floor(plotW / 70)));
  // Runs all on one day are told apart by the time.
  var tick = runs.length && day(runs[0].at) === day(runs[runs.length - 1].at) ? clock : day;
  var out = '<svg class="chart" viewBox="0 0 ' + W + " " + H + '" role="img" aria-label="' + esc(label) + '">' + frame(W, H, 0, max, format);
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
    // Every nth run's date, and the last run's, unless it would sit on the one before.
    if ((i % every === 0 && runs.length - 1 - i >= every) || i === runs.length - 1) out += '<text x="' + (x + bw / 2) + '" y="' + (H - 6) + '" text-anchor="middle">' + esc(tick(r.at)) + "</text>";
    out += '<rect class="hit" tabindex="0" x="' + (44 + band * i) + '" y="8" width="' + band + '" height="' + plotH + '" data-tip="' + esc(tipOf(r)) + '" aria-label="' + esc(tipOf(r).replace(/\n/g, ", ")) + '"></rect>';
  });
  return out + "</svg>";
}
// Series over the runs as lines, with a crosshair that snaps to the nearest run. `series` names
// each point's key, class and label; by default one series under "v". Each line ends in its value,
// named when there are several, nudged apart so the labels never overlap.
var LINES = [];
function lineChart(W, points, min, max, format, label, series) {
  series = series || [{ k: "v", cls: "s1" }];
  var many = series.length > 1;
  var H = 200, L = 44, R = many ? 120 : 72, T = 8, B = 22, id = "line" + LINES.length;
  var x = function (i) { return L + (W - L - R) * (points.length === 1 ? 0.5 : i / (points.length - 1)); };
  var y = function (v) { return T + (H - T - B) * (1 - (v - min) / (max - min || 1)); };
  var out = '<svg class="chart" id="' + id + '" viewBox="0 0 ' + W + " " + H + '" role="img" aria-label="' + esc(label) + '">';
  [0, 0.5, 1].forEach(function (f) {
    var v = min + (max - min) * f;
    out += '<line class="grid" x1="' + L + '" x2="' + (W - R) + '" y1="' + y(v) + '" y2="' + y(v) + '"></line><text x="' + (L - 6) + '" y="' + (y(v) + 4) + '" text-anchor="end">' + esc(format(v)) + "</text>";
  });
  // Narrow charts date their ends briefly, by the time when every run is on one day.
  var tick = W - L - R >= 300 ? short : points.length && day(points[0].at) === day(points[points.length - 1].at) ? clock : day;
  [0, points.length - 1].forEach(function (i) { out += '<text x="' + x(i) + '" y="' + (H - 6) + '" text-anchor="' + (i ? "end" : "start") + '">' + esc(tick(points[i].at)) + "</text>"; });
  var ends = [];
  series.forEach(function (s) {
    var d = "", last = null;
    points.forEach(function (p, i) { if (p[s.k] == null) return; d += (d ? "L" : "M") + x(i).toFixed(1) + " " + y(p[s.k]).toFixed(1); last = i; });
    if (d) out += '<path class="line ' + s.cls + '" d="' + d + '"></path>';
    if (last !== null) ends.push({ s: s, i: last, v: points[last][s.k] });
  });
  ends.sort(function (a, b) { return y(a.v) - y(b.v); });
  var below = -Infinity;
  ends.forEach(function (e) {
    var ly = Math.max(y(e.v) + 4, below + 14);
    below = ly;
    out += '<circle class="dot ' + e.s.cls + '" cx="' + x(e.i) + '" cy="' + y(e.v) + '" r="4"></circle><text class="label" x="' + (x(e.i) + 8) + '" y="' + ly + '">' + esc(many ? e.s.name + " " + pct(e.v) : format(e.v)) + "</text>";
  });
  out += '<line class="cross" y1="' + T + '" y2="' + (H - B) + '" visibility="hidden"></line>';
  out += '<rect class="hitarea" x="' + L + '" y="' + T + '" width="' + (W - L - R) + '" height="' + (H - T - B) + '" fill="transparent" tabindex="0" aria-label="' + esc(label) + ': move along the runs with the arrow keys"></rect></svg>';
  LINES.push({ id: id, points: points, x: x, W: W, L: L, R: R });
  return out;
}
function wireLines() {
  LINES.forEach(function (chart) {
    var svg = document.getElementById(chart.id);
    if (!svg) return;
    var cross = svg.querySelector(".cross"), hit = svg.querySelector(".hitarea"), n = chart.points.length, at = n - 1;
    function show(i, cx, cy) {
      at = Math.max(0, Math.min(n - 1, i));
      cross.setAttribute("x1", chart.x(at)); cross.setAttribute("x2", chart.x(at)); cross.setAttribute("visibility", "visible");
      showTip(chart.points[at].tip, cx, cy);
    }
    function hide() { cross.setAttribute("visibility", "hidden"); tip.hidden = true; }
    hit.addEventListener("mousemove", function (e) {
      var box = svg.getBoundingClientRect(), px = (e.clientX - box.left) / box.width * chart.W;
      show(Math.round((px - chart.L) / (chart.W - chart.L - chart.R) * (n - 1)), e.clientX, e.clientY);
    });
    hit.addEventListener("mouseleave", hide);
    hit.addEventListener("blur", hide);
    hit.addEventListener("keydown", function (e) {
      if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
      e.preventDefault();
      var box = svg.getBoundingClientRect(), i = at + (e.key === "ArrowRight" ? 1 : -1);
      show(i, box.left + chart.x(Math.max(0, Math.min(n - 1, i))) / chart.W * box.width, box.top + 40);
    });
    hit.addEventListener("focus", function () { var box = svg.getBoundingClientRect(); show(at, box.left + chart.x(at) / chart.W * box.width, box.top + 40); });
  });
}

// ---------------------------------------------------------------- what the pages share
// The first line of an error with what varies between tests taken out: numbers, paths, addresses.
function signature(text) {
  return firstLine(text).replace(/(?:[A-Za-z]:)?[\w.\/\\-]*[\/\\][\w.\/\\-]+(?::\d+)*/g, "‹path›").replace(/[\w.-]+\.luau?(?::\d+)*/g, "‹file›")
    .replace(/0x[0-9a-f]+/gi, "#").replace(/-?\d+(?:\.\d+)?(?:e[+-]?\d+)?/gi, "#").replace(/\s+/g, " ").trim() || "(no message)";
}
function testHref(t) { return link({ view: "tests", test: t.key, lv: "all", ls: "", lq: "" }); }
function testLink(t) { return '<a href="' + testHref(t) + '">' + esc(t.x.name) + '</a> <span class="muted small">' + esc(t.f.file) + "</span>"; }
// A test in a short list: its icon, its name over its file and line, and a number at the right.
function rowItem(t, right, status) {
  return "<li>" + icon(status || t.status) + '<span class="grow"><a href="' + testHref(t) + '">' + esc(t.x.name) + "</a>" +
    '<span class="sub">' + esc(t.f.file) + (t.x.line ? ":" + t.x.line : "") + (t.change === "new" ? ' · <span class="poor">new failure</span>' : "") + "</span></span>" +
    (right ? '<span class="num">' + right + "</span>" : "") + "</li>";
}
function brokenItem(f) {
  return "<li>" + icon("failed") + '<span class="grow"><a href="' + link({ view: "tests", test: null, "in": f.file }) + '">' + esc(f.file) + '</a><span class="sub">did not run: ' + esc(firstLine(f.error)) + "</span></span></li>";
}
function rows(items, render, none) {
  return items.length ? '<ul class="rows">' + items.map(render).join("") + "</ul>" : '<p class="none">' + none + "</p>";
}
function headLink(href, label) { return '<a class="head-link" href="' + href + '">' + label + ' <span aria-hidden="true">→</span></a>'; }
function kpi(label, value, sub) {
  return '<div class="kpi"><div class="label">' + label + '</div><div class="value">' + value + '</div><div class="sub">' + (sub || "") + "</div></div>";
}
function dl(pairs) { return '<dl class="env">' + pairs.map(function (p) { return "<dt>" + p[0] + "</dt><dd>" + p[1] + "</dd>"; }).join("") + "</dl>"; }
function grid(html) { return '<div class="grid">' + html + "</div>"; }

// Tests that changed between passing and failing across the kept runs, the most unstable first.
function unstableOf(c) {
  if (c.unstable) return c.unstable;
  var out = [];
  c.tests.forEach(function (t) {
    var past = pastOf(c, t);
    if (past.length < 2) return;
    var st = stability(past);
    if (st.unstable > 0) out.push({ t: t, st: st });
  });
  out.sort(function (a, b) { return b.st.rate - a.st.rate || b.st.unstable - a.st.unstable; });
  return (c.unstable = out);
}
function slowestOf(c) {
  return c.slowest || (c.slowest = c.tests.filter(function (t) { return t.status !== "skipped"; }).sort(function (a, b) { return b.x.seconds - a.x.seconds; }));
}
// Failures with the same signature are one group; spec files that did not run join by their error.
function failureGroups(c) {
  if (c.groups) return c.groups;
  var groups = {}, keys = [];
  var add = function (text) {
    var k = signature(text);
    if (!groups[k]) { groups[k] = { key: k, tests: [], files: [] }; keys.push(k); }
    return groups[k];
  };
  c.tests.forEach(function (t) { if (t.status === "failed") add(t.x.error).tests.push(t); });
  c.run.results.forEach(function (f) { if (f.error) add(f.error).files.push(f); });
  return (c.groups = keys.map(function (k) { return groups[k]; }).sort(function (a, b) { return (b.tests.length + b.files.length) - (a.tests.length + a.files.length); }));
}

// ---------------------------------------------------------------- trends
var TREND_FIRST = "The trends start with the second run. Keep the report folder (<code>.playthrough/</code>) between runs, in CI too, and each run adds a point; the last 30 are kept.";
// The kept runs, oldest first, ending with this one.
function keptRuns(c) {
  var runs = c.runs.slice();
  if (c.cur < 0) runs.push(Object.assign({ at: c.run.startedAt, seconds: c.run.seconds }, c.totals));
  return runs;
}
function countOf(r, k) { return (r[k] || 0) + (k === "failed" ? r.broken || 0 : 0); }
var TREND_KEYS = ["passed", "flaky", "failed", "skipped"];
var TREND_COLORS = { passed: "var(--good)", flaky: "var(--flaky)", failed: "var(--bad)", skipped: "var(--skip)" };
function passRateChart(runs) {
  var rates = runs.map(function (r) { var v = passRate(r); return { at: r.at, v: v, tip: when(r.at) + "\nPass rate " + (v == null ? "–" : pct(v)) + "\n" + ((r.passed || 0) + (r.flaky || 0)) + " passed, " + countOf(r, "failed") + " failed" }; });
  var lowest = Math.min.apply(null, rates.filter(function (p) { return p.v != null; }).map(function (p) { return p.v; }).concat([100]));
  var floor = Math.max(0, Math.min(90, Math.floor(lowest / 10) * 10));
  return chartBox(function (W) { return lineChart(W, rates, floor, 100, function (v) { return Math.round(v) + "%"; }, "Pass rate per run"); }, 200);
}
function statusChart(runs) {
  var most = Math.max.apply(null, runs.map(function (r) { return TREND_KEYS.reduce(function (s, k) { return s + countOf(r, k); }, 0); })) || 1;
  most = Math.ceil(most / 2) * 2; // even, so the middle grid line is a whole number of tests
  var tipOf = function (r) {
    return when(r.at) + "\n" + TREND_KEYS.map(function (k) { return STATUS[k].icon + " " + STATUS[k].label + ": " + countOf(r, k); }).join("\n") + (r.broken ? "\n(" + r.broken + " files did not run)" : "") + "\nTook " + dur(r.seconds);
  };
  return '<div class="legend">' + TREND_KEYS.map(function (k) { return '<span style="--swatch:' + TREND_COLORS[k] + '"><span aria-hidden="true">' + STATUS[k].icon + "</span> " + STATUS[k].label + "</span>"; }).join("") + "</div>" +
    chartBox(function (W) { return barChart(W, runs, TREND_KEYS, TREND_COLORS, countOf, most, function (v) { return String(Math.round(v)); }, tipOf, "Tests per run by status"); }, 200);
}
function timeChart(runs) {
  var slowest = Math.max.apply(null, runs.map(function (r) { return r.seconds; })) || 1;
  return chartBox(function (W) {
    return barChart(W, runs, ["seconds"], { seconds: "var(--series)" }, function (r) { return r.seconds; }, slowest, dur, function (r) { return when(r.at) + "\nTook " + dur(r.seconds); }, "Time per run");
  }, 200);
}

// ---------------------------------------------------------------- dashboard
// Each spec file as a tile coloured by its worst result, with the result's icon, worst first.
function healthGrid(c) {
  var files = c.run.results;
  if (!files.length) return '<p class="none">No spec files ran.</p>';
  var NAMES = ["failed", "flaky", "skipped", "passed"];
  var tiles = files.map(function (f) {
    var counts = {}, worst = f.error ? 0 : list(f.tests).length ? 3 : 2;
    list(f.tests).forEach(function (x) { var s = statusOf(x); counts[s] = (counts[s] || 0) + 1; worst = Math.min(worst, RANK[s]); });
    var what = f.error ? "did not run: " + firstLine(f.error) : NAMES.filter(function (s) { return counts[s]; }).map(function (s) { return counts[s] + " " + STATUS[s].label.toLowerCase(); }).join(", ") || "no tests";
    return { f: f, worst: worst, text: f.file + "\n" + what + "\nTook " + dur(f.seconds) };
  }).sort(function (a, b) { return a.worst - b.worst || a.f.file.localeCompare(b.f.file); });
  // Past a few dozen files the names no longer fit, so each tile is just its icon.
  var dense = files.length > 60;
  return '<div class="health' + (dense ? " dense" : "") + '">' + tiles.map(function (o) {
    var status = NAMES[o.worst];
    return '<a class="' + status + '" href="' + link({ view: "tests", test: null, "in": o.f.file }) + '" data-tip="' + esc(o.text) + '" aria-label="' + esc(o.text.replace(/\n/g, ", ")) + '">' + icon(status) +
      '<span class="label">' + esc(o.f.file.split("/").pop()) + '</span><span class="n">' + list(o.f.tests).length + "</span></a>";
  }).join("") + '</div><div class="legend-row">' + NAMES.map(badge).join("") + '<span class="muted">· the worst result in each file</span></div>';
}
function coverageSummary(c) {
  var k = covCtx(c), cov = k.cov;
  var row = function (label, covered, total) {
    var p = ratio(covered, total);
    return '<div class="cov-row"><span>' + label + "</span>" + meter(cov, p, "of " + label.toLowerCase()) + '<b class="' + cgrade(cov, p) + '">' + cpct(p) + '</b><span class="muted small">' + (total ? covered + "/" + total : "none") + "</span></div>";
  };
  var gaps = k.files.filter(function (f) { return f.unrun > 0; }).sort(function (x, y) { return y.unrun - x.unrun; });
  return row("Lines", cov.covered, cov.total) + row("Functions", cov.functionsCovered, cov.functionsTotal) + row("Branches", cov.branchesCovered, cov.branchesTotal) +
    (cov.threshold > 0 ? '<p class="small ' + (cov.percent + 1e-9 >= cov.threshold ? "good" : "poor") + '">' + (cov.percent + 1e-9 >= cov.threshold ? "✓ Meets" : "✗ Below") + " the minimum of " + cov.threshold + "% of lines.</p>" : "") +
    (gaps.length ? '<p class="small muted">Biggest gap: <a href="' + fileHref(gaps[0].file) + '">' + esc(gaps[0].file.split("/").pop()) + "</a>, " + plural(gaps[0].unrun, "line") + " not run.</p>" : "");
}
function dashboardView(state, c) {
  var runs = keptRuns(c), N = 5;
  var fresh = c.tests.filter(function (t) { return t.change === "new"; });
  var failing = c.tests.filter(function (t) { return t.status === "failed"; });
  var broken = c.run.results.filter(function (f) { return f.error; });
  var unstable = unstableOf(c), slow = slowestOf(c), cov = c.run.coverage;
  var trends = runs.length < 2 ? card("c-12", "Trends", empty(TREND_FIRST)) :
    card("c-6", "Pass rate", passRateChart(runs), headLink(link({ view: "history" }), "History")) +
    card("c-6", "Time per run", timeChart(runs), headLink(link({ view: "performance" }), "Performance"));
  var attention =
    card("c-3", "New failures", c.before ? rows(fresh.slice(0, N), function (t) { return rowItem(t, dur(t.x.seconds)); }, '<span class="good">✓</span> No new failures since the last run.') : '<p class="none">The next run is compared with this one.</p>',
      fresh.length ? headLink(link({ view: "tests", test: null, s: "new" }), "All " + fresh.length) : "") +
    card("c-3", "Failing", failing.length + broken.length ? '<ul class="rows">' + failing.slice(0, N).map(function (t) { return rowItem(t, dur(t.x.seconds)); }).join("") + broken.slice(0, Math.max(0, N - failing.length)).map(brokenItem).join("") + "</ul>" : '<p class="none"><span class="good">✓</span> Nothing failed.</p>',
      failing.length + broken.length ? headLink(link({ view: "failures" }), "All " + (failing.length + broken.length)) : "") +
    card("c-3", "Most unstable", rows(unstable.slice(0, N), function (o) { return rowItem(o.t, pct(o.st.rate) + ' <span class="muted">unstable</span>', o.t.status); }, c.runs.length > 1 ? '<span class="good">✓</span> No test changed between passing and failing.' : "Needs two kept runs or more."),
      unstable.length ? headLink(link({ view: "flaky" }), "All " + unstable.length) : "") +
    card("c-3", "Slowest", rows(slow.slice(0, N), function (t) { return rowItem(t, dur(t.x.seconds)); }, "No tests ran."), slow.length ? headLink(link({ view: "performance" }), "Performance") : "");
  var r = envRows(c), runRows = r.run.slice(0, 6).concat(r.system.filter(function (p) { return p[0] === "Branch" || p[0] === "Commit"; }));
  return grid(overview(state, c) + trends + attention +
    card(cov ? "c-6 m-12" : "c-8", "Spec files (" + c.run.results.length + ")", healthGrid(c), headLink(link({ view: "tests", test: null }), "Tests")) +
    (cov ? card("c-3", "Coverage", coverageSummary(c), headLink(link({ view: "coverage", cv: "overview" }), "Coverage")) : "") +
    card(cov ? "c-3" : "c-4", "Run", dl(runRows), headLink(link({ view: "environment" }), "Environment")));
}

// ---------------------------------------------------------------- failures
function groupCard(c, g, open) {
  var n = g.tests.length + g.files.length, first = g.tests[0];
  var e = parseError(first ? first.x.error : g.files[0].error);
  var where = first && first.x.line ? first.f.file + ":" + first.x.line : null;
  var body = e.diffs.slice(0, 1).map(diffBlock).join("") + '<pre class="error">' + esc(e.message.slice(0, 6).join("\n").replace(/\s+$/, "")) + (e.message.length > 6 ? "\n…" : "") + "</pre>" +
    (where ? '<div class="source-head"><span class="mono">' + esc(where) + "</span>" + editorLink(first.f.file, first.x.line) + "</div>" + snippetTable(c, first.f.file, first.x.line) : "") +
    "<h4>" + (n === 1 ? "Where it failed" : "The " + n + " that failed this way") + '</h4><ul class="rows">' + g.tests.slice(0, 25).map(function (t) { return rowItem(t, dur(t.x.seconds)); }).join("") + g.files.map(brokenItem).join("") +
    (g.tests.length > 25 ? '<li class="muted">… and ' + (g.tests.length - 25) + " more</li>" : "") + "</ul>";
  return '<details class="group panel"' + (open ? " open" : "") + '><summary><span class="count-badge">' + n + '</span> <code class="sig">' + esc(g.key) + "</code></summary>" + body + "</details>";
}
function failuresView(state, c) {
  var groups = failureGroups(c), t = c.totals;
  if (!groups.length) {
    return grid('<section class="panel c-12 all-clear"><div class="big" aria-hidden="true">✓</div><h3>Nothing failed in this run</h3><p class="muted">' +
      (t.all - t.skipped ? "All " + plural(t.all - t.skipped, "test") + " that ran passed" : "No tests ran") +
      (t.flaky ? '; <a href="' + link({ view: "flaky" }) + '">' + plural(t.flaky, "test") + "</a> passed only on a retry" : "") + (t.skipped ? "; " + t.skipped + " skipped" : "") + ".</p></section>");
  }
  var n = t.failed + t.broken;
  return '<p class="lead muted">' + plural(n, "failure") + " in " + plural(groups.length, "group") + ". Failures whose first line matches, numbers and paths aside, are one group.</p>" +
    '<div class="cols">' + groups.map(function (g, i) { return groupCard(c, g, i < 8); }).join("") + "</div>";
}

// ---------------------------------------------------------------- flaky
function flakyView(state, c) {
  var retried = c.tests.filter(function (t) { return t.status === "flaky"; }), unstable = unstableOf(c), env = c.run.environment || {};
  var none = "No test needed a retry in this run." + (env.retries ? "" : " Run with <code>--retries 1</code> to catch tests that pass only on a second try.");
  var table = unstable.length ? '<table class="list"><thead><tr><th>Test</th><th class="num">Unstable</th><th class="num">Flaky</th><th class="num">Failed</th><th class="num">Runs</th><th>Last runs</th></tr></thead><tbody>' +
    unstable.slice(0, 50).map(function (o) {
      return "<tr><td>" + icon(o.t.status) + " " + testLink(o.t) + '</td><td class="num">' + pct(o.st.rate) + '</td><td class="num">' + o.st.flaky + '</td><td class="num">' + o.st.failed + '</td><td class="num">' + o.st.seen + "</td><td>" + mini(c, o.t) + "</td></tr>";
    }).join("") + "</tbody></table>" + (unstable.length > 50 ? '<p class="muted small">… and ' + (unstable.length - 50) + " more.</p>" : "") +
    '<p class="muted small">Unstable: how often a test was flaky, or the opposite of its run before, in the runs it ran in.</p>'
    : '<p class="none">' + (c.runs.length > 1 ? '<span class="good">✓</span> No test changed between passing and failing in the last ' + c.runs.length + " runs." : "This needs two kept runs or more. Keep the report folder between runs.") + "</p>";
  return grid(card("c-4", "Passed only on a retry (" + retried.length + ")", rows(retried, function (t) { return rowItem(t, plural(list(t.x.earlier).length + 1, "attempt"), "flaky"); }, none)) +
    card("c-8", "Changed between passing and failing across the kept runs (" + unstable.length + ")", table));
}

// ---------------------------------------------------------------- performance
function performanceView(state, c) {
  var slow = slowestOf(c), runs = keptRuns(c), b = c.before;
  var sum = slow.reduce(function (s, t) { return s + (t.x.seconds || 0); }, 0);
  var median = slow.length ? slow[Math.floor((slow.length - 1) / 2)].x.seconds : 0;
  var files = c.run.results.slice().sort(function (a, b2) { return b2.seconds - a.seconds; }).slice(0, 20), topFile = (files[0] && files[0].seconds) || 1;
  var stats = '<div class="kpis two">' + kpi("Run took", dur(c.run.seconds), b ? delta(c.run.seconds, b.seconds, false, dur) : "") + kpi("Time in tests", dur(sum), '<span class="muted">' + plural(slow.length, "test") + " that ran</span>") +
    kpi("Average test", dur(slow.length ? sum / slow.length : 0)) + kpi("Median test", dur(median)) +
    (slow.length ? kpi("Slowest test", dur(slow[0].x.seconds), '<a href="' + testHref(slow[0]) + '">' + esc(slow[0].parts[slow[0].parts.length - 1]) + "</a>") : "") +
    (files.length ? kpi("Slowest spec file", dur(files[0].seconds), '<a href="' + link({ view: "tests", test: null, "in": files[0].file }) + '">' + esc(files[0].file.split("/").pop()) + "</a>") : "") + "</div>";
  var top = (slow[0] && slow[0].x.seconds) || 1;
  var tests = slow.length ? '<table class="list"><thead><tr><th>Test</th><th class="num">Time</th><th class="barcol"></th><th class="num">Average</th><th class="num">Change</th></tr></thead><tbody>' + slow.slice(0, 20).map(function (t) {
    var st = stability(pastOf(c, t).slice(0, -1)), avg = st.seen ? st.average / 1000 : null;
    return "<tr><td>" + testLink(t) + '</td><td class="num">' + dur(t.x.seconds) + '</td><td class="barcol"><span class="hbar" style="width:' + Math.max(1, t.x.seconds / top * 100).toFixed(1) + '%"></span></td><td class="num">' + (avg == null ? "–" : dur(avg)) +
      '</td><td class="num">' + (!avg ? "" : Math.abs(t.x.seconds - avg) < avg * 0.1 ? '<span class="delta same">about the same</span>' : delta(t.x.seconds, avg, false, dur)) + "</td></tr>";
  }).join("") + '</tbody></table><p class="muted small">Average and change are against the test\'s earlier kept runs.</p>' : '<p class="none">No tests ran.</p>';
  var fileTable = files.length ? '<table class="list"><thead><tr><th>File</th><th class="num">Tests</th><th class="num">Time</th><th class="barcol"></th></tr></thead><tbody>' + files.map(function (f) {
    return '<tr><td><a href="' + link({ view: "tests", test: null, "in": f.file }) + '">' + esc(f.file) + '</a></td><td class="num">' + list(f.tests).length + '</td><td class="num">' + dur(f.seconds) + '</td><td class="barcol"><span class="hbar" style="width:' + Math.max(1, f.seconds / topFile * 100).toFixed(1) + '%"></span></td></tr>';
  }).join("") + "</tbody></table>" : '<p class="none">No spec files ran.</p>';
  return grid(card("c-4", "Time", stats) + card("c-8", "Time per run", runs.length < 2 ? empty(TREND_FIRST) : timeChart(runs)) +
    card("c-6", "Slowest tests", tests) + card("c-6", "Slowest spec files", fileTable));
}

// ---------------------------------------------------------------- history
function compareSection(state, c) {
  var choices = [];
  c.runs.forEach(function (r, i) { if (i !== c.cur) choices.push(i); });
  if (!choices.length) return card("c-12", "Compare with an earlier run", empty("There is no earlier run to compare with yet. Run again, keeping the report folder: the last 30 runs are kept in <code>data/history.json</code>."));
  var ri = choices[choices.length - 1];
  choices.forEach(function (i) { if (String(c.runs[i].at) === state.cmp) ri = i; });
  var then = c.runs[ri];
  var select = '<label class="field">With <select data-set="cmp" aria-label="The earlier run to compare with">' + choices.slice().reverse().map(function (i) {
    var r = c.runs[i];
    return '<option value="' + r.at + '"' + (i === ri ? " selected" : "") + ">" + esc(short(r.at)) + " · " + (r.passed || 0) + " passed, " + ((r.failed || 0) + (r.broken || 0)) + " failed</option>";
  }).join("") + "</select></label>";
  var now = c.totals, groups = { failing: [], fixed: [], added: [], slower: [], faster: [] }, current = {};
  c.tests.forEach(function (t) {
    current[t.id] = true;
    var was = code(c, ri, t.id), i = c.index[t.id];
    if (was === ".") { groups.added.push(t); return; }
    if (t.status === "failed" && was !== "f") groups.failing.push(t);
    if (was === "f" && (t.status === "passed" || t.status === "flaky")) groups.fixed.push(t);
    if (t.status !== "skipped" && was !== "s") {
      var a = list(then.d)[i] || 0, b = Math.round(t.x.seconds * 1000);
      if (b - a >= 50 && b >= a * 1.2) groups.slower.push({ t: t, a: a, b: b });
      if (a - b >= 50 && a >= b * 1.2) groups.faster.push({ t: t, a: a, b: b });
    }
  });
  var removed = [];
  Object.keys(c.index).forEach(function (id) { if (!current[id] && code(c, ri, id) !== ".") removed.push(id); });
  groups.slower.sort(function (p, q) { return (q.b - q.a) - (p.b - p.a); });
  groups.faster.sort(function (p, q) { return (q.a - q.b) - (p.a - p.b); });
  var thenAll = (then.passed || 0) + (then.failed || 0) + (then.flaky || 0) + (then.skipped || 0);
  var lines = [["Tests", thenAll, now.all, null, String], ["Pass rate", passRate(then), passRate(now), true, function (v) { return v == null ? "–" : pct(v); }],
    ["Failed", (then.failed || 0) + (then.broken || 0), now.failed + now.broken, false, String], ["Flaky", then.flaky || 0, now.flaky, false, String],
    ["Skipped", then.skipped || 0, now.skipped, null, String], ["Time", then.seconds, c.run.seconds, false, dur]];
  var table = '<table class="list compare"><thead><tr><th></th><th class="num">Then</th><th class="num">Now</th><th class="num">Change</th></tr></thead><tbody>' + lines.map(function (r) {
    return "<tr><td>" + r[0] + '</td><td class="num">' + r[4](r[1]) + '</td><td class="num">' + r[4](r[2]) + '</td><td class="num">' +
      delta(r[2], r[1], r[3], r[0] === "Pass rate" ? function (d) { return d.toFixed(1) + " pts"; } : r[4]) + "</td></tr>";
  }).join("") + "</tbody></table>";
  var part = function (title, items, render) {
    if (!items.length) return "";
    return "<div><h4>" + title + ' <span class="muted">(' + items.length + ")</span></h4><ul class=\"plain\">" + items.slice(0, 30).map(function (o) { return "<li>" + render(o) + "</li>"; }).join("") +
      (items.length > 30 ? '<li class="muted">… and ' + (items.length - 30) + " more</li>" : "") + "</ul></div>";
  };
  var moved = function (o) { return testLink(o.t) + ' <span class="num">' + dur(o.a / 1000) + " → " + dur(o.b / 1000) + "</span> " + delta(o.b, o.a, false, function (d) { return dur(d / 1000); }); };
  var body = part("Newly failing", groups.failing, function (t) { return icon("failed") + " " + testLink(t); }) +
    part("Fixed", groups.fixed, function (t) { return icon(t.status) + " " + testLink(t); }) +
    part("Added", groups.added, function (t) { return icon(t.status) + " " + testLink(t); }) +
    part("Removed", removed, function (id) { return '<span class="muted">' + esc(id) + "</span>"; }) +
    part("Slower", groups.slower, moved) + part("Faster", groups.faster, moved);
  return card("c-12", "Compare with an earlier run", '<div class="compare-grid"><div>' + table + "</div>" + (body ? '<div class="cols tight">' + body + "</div>" : '<p class="muted">No test was added, removed, newly failing, fixed, or much slower or faster.</p>') + "</div>", select);
}
function historyView(state, c) {
  var runs = keptRuns(c);
  var charts = runs.length < 2 ? card("c-12", "Trends", empty(TREND_FIRST)) :
    card("c-4", "Pass rate", passRateChart(runs)) + card("c-4", "Tests per run", statusChart(runs)) + card("c-4", "Time per run", timeChart(runs));
  // The kept runs as a table: the charts' numbers without hovering.
  var table = '<table class="list"><thead><tr><th>Run</th><th class="num">Pass rate</th><th class="num">Passed</th><th class="num">Flaky</th><th class="num">Failed</th><th class="num">Skipped</th><th class="num">Files that did not run</th><th class="num">Time</th></tr></thead><tbody>' +
    runs.slice().reverse().map(function (r) {
      var rate = passRate(r), now = r.at === c.run.startedAt;
      return "<tr" + (now ? ' class="now"' : "") + "><td>" + esc(when(r.at)) + (now ? ' <span class="pill muted">this run</span>' : "") + '</td><td class="num">' + (rate == null ? "–" : pct(rate)) + '</td><td class="num">' + (r.passed || 0) + '</td><td class="num">' + (r.flaky || 0) + '</td><td class="num">' + (r.failed || 0) + '</td><td class="num">' +
        (r.skipped || 0) + '</td><td class="num">' + (r.broken || 0) + '</td><td class="num">' + dur(r.seconds) + "</td></tr>";
    }).join("") + "</tbody></table>";
  return grid(charts + card("c-12", "Kept runs (" + runs.length + ")", '<div class="scroll-x">' + table + "</div>") + compareSection(state, c));
}

// ---------------------------------------------------------------- environment
function envRows(c) {
  var run = c.run, env = run.environment || {}, out = { run: [], system: [] };
  var add = function (part, label, value) { if (value !== undefined && value !== null && value !== "") out[part].push([label, value]); };
  add("run", "Started", esc(when(run.startedAt)));
  add("run", "Took", dur(run.seconds));
  add("run", "Spec files", run.results.length);
  add("run", "Tests", c.totals.all);
  add("run", "Workers", esc(env.workers));
  add("run", "Retries", esc(env.retries));
  add("run", "Kind", esc(LABEL[c.kind] || c.kind));
  if (run.shards > 1) add("run", "Shards merged", run.shards);
  add("run", "Shard", esc(env.shard));
  add("run", "Limited to", env.filter ? "<code>" + esc(env.filter) + "</code>" : "");
  add("run", "Coverage threshold", run.coverage && run.coverage.threshold ? esc(run.coverage.threshold) + "%" : "");
  add("system", "Branch", env.branch ? "<code>" + esc(env.branch) + "</code>" : "");
  add("system", "Commit", env.commit ? "<code>" + esc(env.commit) + "</code>" : "");
  add("system", "CI", env.ci ? esc(env.ci) + (/^https?:\/\//.test(env.job || "") ? ' · <a href="' + esc(env.job) + '">the job</a>' : "") : "");
  add("system", "Playthrough", esc(env.playthrough));
  add("system", "Lune", esc(env.lune));
  add("system", "System", env.os ? esc(env.os + (env.arch ? " " + env.arch : "")) : "");
  add("system", "Report written", DATA.generatedAt ? esc(when(DATA.generatedAt)) : "");
  return out;
}
function environmentView(state, c) {
  var r = envRows(c);
  return grid(card("c-6", "This run", dl(r.run)) + card("c-6", "Source, versions and system", r.system.length ? dl(r.system) : '<p class="none">Nothing was recorded.</p>'));
}
var VIEWS = { dashboard: dashboardView, failures: failuresView, flaky: flakyView, performance: performanceView, history: historyView, environment: environmentView };

// ---------------------------------------------------------------- behaviour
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
  tip.style.left = Math.max(8, Math.min(window.innerWidth - w - 8, x + 12)) + "px";
  tip.style.top = (y - h - 12 < 8 ? y + 16 : y - h - 12) + "px";
}
document.addEventListener("mouseover", function (e) {
  var el = e.target.closest && e.target.closest("[data-tip]");
  if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), e.clientX || r.left, e.clientY || r.top); }
});
document.addEventListener("mousemove", function (e) {
  var el = e.target.closest && e.target.closest("[data-tip]");
  if (el && !tip.hidden) showTip(el.getAttribute("data-tip"), e.clientX, e.clientY);
});
document.addEventListener("mouseout", function (e) { if (e.target.closest && e.target.closest("[data-tip]")) tip.hidden = true; });
document.addEventListener("focusin", function (e) {
  var el = e.target.closest && e.target.closest("[data-tip]");
  if (el) { var r = el.getBoundingClientRect(); showTip(el.getAttribute("data-tip"), r.left + r.width / 2, r.top); }
});
document.addEventListener("focusout", function (e) { if (e.target.closest && e.target.closest("[data-tip]")) tip.hidden = true; });

function copy(text, button) {
  var done = function () { var old = button.textContent; button.textContent = "Copied"; say("Copied: " + text); setTimeout(function () { button.textContent = old; }, 1500); };
  var fallback = function () {
    var area = document.createElement("textarea");
    area.value = text; area.setAttribute("readonly", ""); area.style.position = "fixed"; area.style.opacity = "0";
    document.body.appendChild(area); area.select();
    try { document.execCommand("copy"); done(); } catch (err) { window.prompt("Copy the command:", text); }
    document.body.removeChild(area);
  };
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, fallback);
  else fallback();
}
function download(state) {
  var run = DATA.runs[state.kind];
  var blob = new Blob([JSON.stringify({ project: DATA.project, run: run, history: (DATA.history || {})[state.kind] }, null, 2)], { type: "application/json" });
  var a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = "playthrough-" + state.kind + "-" + new Date(run.startedAt * 1000).toISOString().slice(0, 19).replace(/[:T]/g, "-") + ".json";
  document.body.appendChild(a); a.click(); document.body.removeChild(a);
  setTimeout(function () { URL.revokeObjectURL(a.href); }, 1000);
}
var THEMES = ["system", "light", "dark"];
function cycleTheme() {
  var now = document.documentElement.getAttribute("data-theme") || "system";
  var next = THEMES[(THEMES.indexOf(now) + 1) % THEMES.length];
  if (next === "system") document.documentElement.removeAttribute("data-theme"); else document.documentElement.setAttribute("data-theme", next);
  try { if (next === "system") localStorage.removeItem("playthrough-theme"); else localStorage.setItem("playthrough-theme", next); } catch (err) { /* storage can be off for files */ }
  render(true);
  var b = app.querySelector("[data-theme-toggle]");
  if (b) b.focus();
  say("Theme: " + next);
}
var helpReturn = null;
function help(open) {
  var box = document.getElementById("help");
  if (open === undefined) open = box.hidden;
  box.hidden = !open;
  if (open) { helpReturn = document.activeElement; box.querySelector("button").focus(); }
  else if (helpReturn) helpReturn.focus();
}
function expandAll(open) {
  app.querySelectorAll("details.file, details.desc, details.group").forEach(function (d) { d.open = open; if (open && d.matches(".file")) fillGroup(d); });
}

var SHOWN = null; // the state the page was last drawn for
function render(keepScroll) {
  var state = readState();
  SHOWN = state;
  tip.hidden = true;
  CHARTS = [];
  if (!KINDS.length) {
    app.innerHTML = '<main id="main" tabindex="-1"><div class="empty first">This report has no runs yet. Run <code>playthrough test</code> for the unit specs or <code>playthrough run</code> for the end-to-end specs, then open the report again with <code>playthrough show-report</code>.</div></main>';
    return;
  }
  var c = ctx(state.kind), v = state.view, body, title = PAGES.filter(function (p) { return p[0] === v; })[0][1];
  var oneTest = v === "tests" && state.test && !wide();
  JUMP = -1; RANGES = [];
  if (v === "coverage") body = coverageView(state, c);
  else if (oneTest) body = testView(state, c);
  else if (v === "tests") body = testsView(state, c);
  else body = VIEWS[v](state, c);
  app.innerHTML = '<a class="skip" href="#" data-skip>Skip to the content</a>' + header(state, c) + '<main id="main" tabindex="-1">' + (oneTest ? "" : '<h2 class="sr-only">' + title + "</h2>") + body + "</main>";
  pageTitle(state, c);
  if (v === "tests" && !oneTest) { refreshList(state, c, false); fillDetail(state, c, true); }
  if (app.querySelector('[data-part="cov-list"]')) { covRefreshList(state, c, false); fillCovDetail(state, c, true); }
  if (oneTest) {
    var t = c.byKey[state.test];
    if (t && t.x.trace && t.x.trace.length) wireTrace(t.x);
  }
  drawCharts();
  if (!keepScroll) window.scrollTo(0, 0);
}
// Only the open test changed, and it shows in the pane: redraw the pane, not the list beside it.
function paneOnly(before, now) {
  if (!before || before.view !== now.view) return false;
  if (now.view === "tests" && app.querySelector('[data-part="detail"]')) {
    return Object.keys(KEYS).every(function (k) { return k === "test" || k === "lv" || k === "ls" || k === "lq" || before[k] === now[k]; });
  }
  if (now.view === "coverage" && app.querySelector('[data-part="cov-detail"]')) {
    return Object.keys(KEYS).every(function (k) { return k === "file" || before[k] === now[k]; });
  }
  return false;
}
function pageTitle(state, c) {
  var title = PAGES.filter(function (p) { return p[0] === state.view; })[0][1];
  if (state.view === "tests" && state.test && c.byKey[state.test]) title = c.byKey[state.test].x.name;
  if (state.view === "coverage" && state.cv === "files" && state.file) title = state.file.split("/").pop() + " · Coverage";
  document.title = title + " · " + (DATA.project ? DATA.project + " · " : "") + "Playthrough report";
}
function refresh(keepScroll) {
  var state = readState();
  if (paneOnly(SHOWN, state)) {
    var fresh = SHOWN.test !== state.test || SHOWN.file !== state.file;
    SHOWN = state;
    var c = ctx(state.kind);
    if (state.view === "tests") fillDetail(state, c, fresh); else fillCovDetail(state, c, fresh);
    pageTitle(state, c);
  } else render(keepScroll);
}

// Typing in a search box filters as it goes, without rebuilding the page around the box.
var typing = null;
app.addEventListener("input", function (event) {
  var input = event.target;
  if (input.matches("[data-search]")) {
    clearTimeout(typing);
    typing = setTimeout(function () {
      var change = {};
      change[input.getAttribute("data-search") || "q"] = input.value;
      history.replaceState(null, "", link(change));
      var state = readState();
      SHOWN = state;
      if (state.view === "tests") refreshList(state, ctx(state.kind), true);
      else if (app.querySelector('[data-part="cov-list"]')) covRefreshList(state, ctx(state.kind), true);
      else { render(true); var again = app.querySelector("[data-search]"); again.focus(); again.setSelectionRange(again.value.length, again.value.length); }
    }, 120);
  } else if (input.matches("[data-log-search]")) {
    clearTimeout(typing);
    typing = setTimeout(function () {
      history.replaceState(null, "", link({ lq: input.value }));
      var state = readState(), t = ctx(state.kind).byKey[state.test];
      SHOWN = state;
      if (t) app.querySelector('[data-part="logs"]').innerHTML = logsList(state, list(t.x.logs));
    }, 120);
  }
});
app.addEventListener("change", function (event) {
  var select = event.target.closest("[data-set]");
  if (!select) return;
  var change = {};
  change[select.getAttribute("data-set")] = select.value;
  history.replaceState(null, "", link(change));
  refresh(true);
  var again = app.querySelector('[data-set="' + select.getAttribute("data-set") + '"]');
  if (again) again.focus();
});
app.addEventListener("click", function (event) {
  var target = event.target;
  var line = target.closest("[data-line]");
  if (line) {
    event.preventDefault();
    var row = document.getElementById("L" + line.getAttribute("data-line"));
    if (row) reveal(row);
    return;
  }
  if (target.closest("[data-skip]")) { event.preventDefault(); document.getElementById("main").focus(); return; }
  var b = target.closest("button");
  if (!b) return;
  if (b.hasAttribute("data-copy")) copy(b.getAttribute("data-copy"), b);
  else if (b.hasAttribute("data-download")) download(readState());
  else if (b.hasAttribute("data-theme-toggle")) cycleTheme();
  else if (b.hasAttribute("data-help")) help(true);
  else if (b.hasAttribute("data-expand")) expandAll(b.getAttribute("data-expand") === "1");
  else if (b.hasAttribute("data-more")) moreFlat();
  else if (b.hasAttribute("data-jump")) jump(+b.getAttribute("data-jump"));
  else if (b.hasAttribute("data-sort")) {
    // A column sorts its default way first (worst first, or most lines not run), then the other.
    var key = b.getAttribute("data-sort"), now = readState().co, first = COV_SORTS[key][1] > 0 ? key : "-" + key;
    history.replaceState(null, "", link({ co: now === first ? (first.charAt(0) === "-" ? key : "-" + key) : first }));
    var state = readState();
    SHOWN = state;
    covRefreshList(state, ctx(state.kind), true);
    var again = app.querySelector('[data-sort="' + key + '"]');
    if (again) again.focus();
  }
});
// A file's tests are built when its group first opens.
app.addEventListener("toggle", function (event) {
  var d = event.target;
  if (d.matches && d.matches("details.file") && d.open) fillGroup(d);
}, true);
document.getElementById("help").addEventListener("click", function (event) {
  if (event.target.id === "help" || event.target.closest("[data-close]")) help(false);
});
function moveFocus(step) {
  var rows = Array.prototype.slice.call(app.querySelectorAll("a.test, a.cov-file"));
  if (!rows.length) return;
  var at = rows.indexOf(document.activeElement);
  var next = rows[Math.max(0, Math.min(rows.length - 1, at < 0 ? (step > 0 ? 0 : rows.length - 1) : at + step))];
  next.focus();
  next.scrollIntoView({ block: "nearest" });
}
document.addEventListener("keydown", function (event) {
  var helpBox = document.getElementById("help");
  if (event.key === "Escape") {
    if (!helpBox.hidden) { help(false); event.preventDefault(); return; }
    if (event.target.matches && event.target.matches("input")) { event.target.blur(); return; }
    var s = readState();
    if (s.test && s.view === "tests") location.hash = link({ test: null });
    if (s.file && s.view === "coverage" && s.cv === "files") location.hash = link({ file: null });
    return;
  }
  if (!helpBox.hidden && event.key === "Tab") { event.preventDefault(); helpBox.querySelector("button").focus(); return; }
  if (event.ctrlKey || event.metaKey || event.altKey || (event.target.closest && event.target.closest("input, select, textarea"))) return;
  if (!KINDS.length) return;
  var state = readState(), run = DATA.runs[state.kind];
  if (event.key === "/") {
    var input = app.querySelector("[data-search]") || app.querySelector("[data-log-search]");
    if (input) { input.focus(); input.select(); event.preventDefault(); }
  } else if (event.key === "?") { help(); event.preventDefault(); }
  else if (event.key === "j" || event.key === "k") {
    var open = (state.view === "tests" && state.test) || (state.view === "coverage" && state.cv === "files" && state.file);
    if (open) { var to = app.querySelector(event.key === "j" ? "[data-next]" : "[data-prev]"); if (to) location.hash = to.getAttribute("href"); }
    else if (state.view === "tests" || state.view === "coverage") moveFocus(event.key === "j" ? 1 : -1);
  } else if (event.key === "n" || event.key === "p") {
    if (state.view === "coverage" && state.file) { jump(event.key === "n" ? 1 : -1); event.preventDefault(); }
  } else if (event.key === "f") {
    location.hash = link({ view: "tests", test: null, s: state.s === "failed" ? "all" : "failed" });
  } else if (/^[1-9]$/.test(event.key)) {
    var page = pagesOf(run)[+event.key - 1];
    if (page) location.hash = link({ view: page[0] });
  }
});
window.addEventListener("hashchange", function () { refresh(false); });
window.addEventListener("beforeprint", function () { expandAll(true); });
// Charts follow their box's width; crossing the wide breakpoint adds or removes the test pane.
var resizing = null, wasWide = wide();
window.addEventListener("resize", function () {
  clearTimeout(resizing);
  resizing = setTimeout(function () {
    if (wide() !== wasWide) { wasWide = wide(); render(true); } else drawCharts();
  }, 150);
});
render(false);
})();
]==]
