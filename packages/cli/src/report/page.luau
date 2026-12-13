--!strict
-- The HTML report (index.html in the report folder): one self-contained page with the data in it,
-- so it opens straight from disk, works offline and can be passed around as one file. Its script
-- (app.luau) draws three views from the data: the tests, with each test's error, source, attempts,
-- trace, steps, logs and history; the coverage, when no coverage site was written; and insights:
-- what changed since the last run, failures grouped by error, trends, flaky and slow tests, a
-- comparison with any kept run, and the environment.

local process = require("@lune/process")
local serde = require("@lune/serde")
local document = require("./document")
local history = require("./history")
local icon = require("../util/icon")

local page = {}

export type Runs = { [string]: document.Document }
export type Options = {
	traceFile: string?, -- the trace page beside the report, when there is one
	root: string?, -- the project's folder, for links that open a file in an editor
	generatedAt: number?,
}

-- What the page needs of a document's coverage: the totals and, per file, the source with each
-- statement line's count, the functions and the `if` arms. With a coverage site beside the
-- report, the site shows the files, so the page keeps only the totals.
local function coverageView(doc: document.Document): any
	local result = document.summary(doc)
	local coverage = doc.coverage
	if not result or not coverage then
		return nil
	end
	local files = {}
	if not doc.coverageSite then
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

local CODES = { passed = "p", failed = "f", flaky = "k", skipped = "s" }

export type CompactRun = {
	at: number,
	seconds: number,
	passed: number,
	failed: number,
	flaky: number,
	skipped: number,
	broken: number,
	s: string, -- a letter per id: p passed, f failed, k flaky, s skipped, "." not in this run
	d: { number }, -- each test's time in milliseconds, 0 when it was not in the run
}
export type CompactHistory = { ids: { string }, runs: { CompactRun } }

-- A kind's history as the page carries it: each test's id once, and per run one letter and one
-- time per id, so 30 runs of 2,000 tests stay a few hundred kilobytes.
function page.compact(runs: { history.Entry }): CompactHistory
	local ids, seen = {}, {}
	for _, run in runs do
		for id in run.tests do
			if not seen[id] then
				seen[id] = true
				table.insert(ids, id)
			end
		end
	end
	table.sort(ids)
	local out = {}
	for _, run in runs do
		local letters, times = table.create(#ids, "."), table.create(#ids, 0)
		for index, id in ids do
			local test = run.tests[id]
			if test then
				letters[index] = CODES[test.status] or "s"
				times[index] = math.floor((tonumber(test.seconds) or 0) * 1000 + 0.5)
			end
		end
		table.insert(out, {
			at = run.at,
			seconds = run.seconds,
			passed = run.passed,
			failed = run.failed,
			flaky = run.flaky,
			skipped = run.skipped,
			broken = run.broken,
			s = table.concat(letters),
			d = times,
		})
	end
	return { ids = ids, runs = out }
end

-- Everything the page shows, as one table.
function page.model(project: string, runs: Runs, past: history.History, options: Options?): any
	local settings: Options = options or {}
	local model = {
		project = project,
		root = settings.root or (string.gsub(process.cwd, "\\", "/")),
		generatedAt = settings.generatedAt or os.time(),
		traceFile = settings.traceFile,
		runs = {},
		history = {},
	}
	for kind, doc in runs do
		model.runs[kind] = {
			kind = doc.kind,
			startedAt = doc.startedAt,
			seconds = doc.seconds,
			shards = doc.shards,
			results = doc.results,
			coverage = coverageView(doc),
			coverageSite = doc.coverageSite,
			snippets = doc.snippets,
			environment = doc.environment,
		}
		model.history[kind] = page.compact(past[kind] or {})
	end
	return model
end

-- The page for the latest run of each kind, with their history. `project` names the page.
function page.html(project: string, runs: Runs, past: history.History, options: Options?): string
	-- "<" never reaches the page raw, so no text in the data can close the script tag.
	local data = string.gsub(serde.encode("json", page.model(project, runs, past, options)), "<", "\\u003c")
	return table.concat({
		"<!DOCTYPE html>",
		'<html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		icon.link,
		"<title>Playthrough report</title>",
		-- The chosen theme applies before the page draws, so it never flashes the other one.
		'<script>try{var t=localStorage.getItem("playthrough-theme");if(t==="light"||t==="dark")document.documentElement.setAttribute("data-theme",t)}catch(e){}</script>',
		`<style>{page.STYLE}{page.REPORT_STYLE}</style></head><body>`,
		'<div id="app"><p class="loading">Loading the report…</p></div>',
		'<div id="tip" role="tooltip" hidden></div>',
		'<div id="live" class="sr-only" aria-live="polite"></div>',
		page.HELP,
		`<script id="playthrough-data" type="application/json">{data}</script>`,
		`<script>{page.SCRIPT}</script>`,
		"</body></html>",
	}, "\n")
end

page.HELP = table.concat({
	'<div id="help" class="overlay" hidden><div class="dialog" role="dialog" aria-modal="true" aria-labelledby="help-title">',
	'<div class="dialog-head"><h2 id="help-title">Keyboard shortcuts</h2><button type="button" class="small" data-close>Close <kbd>Esc</kbd></button></div>',
	'<table class="list keys"><tbody>',
	"<tr><td><kbd>/</kbd></td><td>Search the tests, or the logs of the open test</td></tr>",
	"<tr><td><kbd>j</kbd> <kbd>k</kbd></td><td>Next and previous test, in the list or in a test</td></tr>",
	"<tr><td><kbd>f</kbd></td><td>Show only the failures, or everything again</td></tr>",
	"<tr><td><kbd>Esc</kbd></td><td>Back from a test to the list; leave a search box; close this</td></tr>",
	"<tr><td><kbd>?</kbd></td><td>Show or hide these shortcuts</td></tr>",
	"<tr><td><kbd>←</kbd> <kbd>→</kbd></td><td>Along a trend chart, when it has focus</td></tr>",
	"<tr><td><kbd>↑</kbd> <kbd>↓</kbd></td><td>Through a trace's commands</td></tr>",
	"</tbody></table></div></div>",
})

-- The colours of each theme. Dark follows the system unless the page sets data-theme (the
-- report's theme button does), so both are written twice: for the system and for the choice.
local LIGHT = [[
  --bg: #ffffff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de; --panel: #f6f8fa; --accent: #0969da;
  --good-text: #1a7f37; --flaky-text: #9a6700; --bad-text: #cf222e; --skip-text: #656d76;
  --good: #0aac23; --flaky: #fbb315; --bad: #dc3c3d; --skip: #b1b8c0; --series: #257de0;
  --hit: #dafbe1; --miss: #ffebe9; --badbg: #ffebe9; --goodbg: #dafbe1; --surface: #ffffff;]]
local DARK = [[
  --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d; --panel: #161b22; --accent: #4493f8;
  --good-text: #3fb950; --flaky-text: #d29922; --bad-text: #f85149; --skip-text: #8d96a0;
  --skip: #59636e; --series: #338ced; --hit: #12261e; --miss: #2d1214; --badbg: #2d1214; --goodbg: #12261e; --surface: #0d1117;]]

page.STYLE = table.concat({
	`:root \{ color-scheme: light dark;{LIGHT} }`,
	":root[data-theme=light] { color-scheme: light; }",
	`@media (prefers-color-scheme: dark) \{ :root:not([data-theme=light]) \{{DARK} } }`,
	`:root[data-theme=dark] \{ color-scheme: dark;{DARK} }`,
	"",
}, "\n") .. [==[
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

page.SCRIPT = require("./app")

-- What only the report page uses (the coverage site shares STYLE, not this).
page.REPORT_STYLE = [==[
main { max-width: 1480px; }
main:focus { outline: none; }
.sr-only { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; border: 0; }
.skip { position: absolute; left: 8px; top: -40px; padding: 6px 12px; background: var(--fg); color: var(--bg); border-radius: 6px; z-index: 20; }
.skip:focus { top: 8px; }
header .tools { display: flex; gap: 6px; margin-left: auto; }
button.small, a.button { display: inline-flex; align-items: center; gap: 6px; padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); cursor: pointer; font: inherit; font-size: 13px; text-decoration: none; }
button.small:hover, a.button:hover { background: var(--panel); text-decoration: none; }
kbd { font: 11px/1 ui-monospace, SFMono-Regular, Consolas, monospace; padding: 2px 5px; border: 1px solid var(--line); border-bottom-width: 2px; border-radius: 4px; background: var(--panel); color: var(--fg); }
select { padding: 4px 8px; border: 1px solid var(--line); border-radius: 6px; background: var(--bg); color: var(--fg); font: inherit; font-size: 13px; }
.field { display: inline-flex; align-items: center; gap: 6px; color: var(--muted); font-size: 13px; }
.small { font-size: 12px; }
h4 { font-size: 13px; margin: 18px 0 6px; color: var(--muted); font-weight: 600; }
.block { margin: 28px 0; }
.block-head { display: flex; align-items: center; gap: 12px; flex-wrap: wrap; margin: 0 0 8px; }
.block-head h3 { margin: 0; flex: 1; }
.empty { padding: 20px 24px; text-align: left; line-height: 1.6; }
.empty.first { margin: 48px auto; max-width: 640px; }

/* The run's summary: the pass rate, the counts with their change, the split by status. */
.overview { border: 1px solid var(--line); border-radius: 10px; padding: 16px 20px; margin: 0 0 20px; background: var(--surface); }
.overview-top { display: flex; flex-wrap: wrap; gap: 16px 40px; align-items: flex-end; }
.hero .label, .tile .label { color: var(--muted); font-size: 12px; }
.hero .value { font-size: 48px; font-weight: 600; line-height: 1.1; }
.hero .sub, .tile .sub { font-size: 12px; }
.tiles { display: flex; flex-wrap: wrap; gap: 12px 32px; }
.tile .value { font-size: 24px; font-weight: 600; line-height: 1.2; }
.delta { font-size: 12px; font-weight: 600; white-space: nowrap; }
.delta.good { color: var(--good-text); } .delta.bad { color: var(--bad-text); } .delta.same { color: var(--muted); font-weight: 400; }
.seg { display: flex; gap: 2px; height: 10px; margin: 16px 0 8px; border-radius: 999px; overflow: hidden; }
.seg > span { display: block; min-width: 3px; }
.seg .passed, .seg-legend .passed .swatch { background: var(--good); } .seg .failed, .seg-legend .failed .swatch { background: var(--bad); }
.seg .flaky, .seg-legend .flaky .swatch { background: var(--flaky); } .seg .skipped, .seg-legend .skipped .swatch { background: var(--skip); }
.seg-legend { display: flex; flex-wrap: wrap; gap: 4px 20px; font-size: 13px; }
.seg-legend .swatch { display: inline-block; width: 10px; height: 10px; border-radius: 2px; margin-right: 6px; vertical-align: -1px; }
.changes { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin-top: 12px; font-size: 13px; }
.changes .chip { padding: 2px 10px; }

/* The tests: a file tree beside the list. */
.layout { display: grid; grid-template-columns: 260px minmax(0, 1fr); gap: 24px; align-items: start; }
.side { position: sticky; top: 12px; max-height: calc(100vh - 24px); overflow: auto; border: 1px solid var(--line); border-radius: 8px; padding: 8px 0; }
.aside-title { font-size: 12px; color: var(--muted); margin: 0 12px 6px; font-weight: 600; text-transform: uppercase; letter-spacing: .04em; }
.tree-list { list-style: none; margin: 0; padding: 0; font-size: 13px; }
.tree-list a { display: flex; gap: 6px; align-items: baseline; padding: 2px 10px 2px calc(12px + var(--d) * 14px); color: var(--fg); }
.tree-list a:hover { background: var(--panel); text-decoration: none; }
.tree-list a[aria-current] { background: var(--panel); box-shadow: inset 3px 0 0 var(--accent); font-weight: 600; }
.tree-list a.folder .label { color: var(--muted); }
.tree-list .label { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.tree-list .n { color: var(--muted); font-variant-numeric: tabular-nums; font-size: 12px; }
.tree-list .bad { color: var(--bad-text); font-size: 12px; font-weight: 600; white-space: nowrap; }
.toolbar { display: flex; flex-wrap: wrap; gap: 8px 12px; align-items: center; margin: 0 0 8px; }
.toolbar.small-gap { gap: 6px 8px; }
.chip-row { display: flex; flex-wrap: wrap; gap: 6px; }
.chip { padding: 3px 10px; font-size: 13px; }
.chip:hover { text-decoration: none; background: var(--panel); }
.toolbar input[type=search] { min-width: 220px; max-width: 360px; }
.toolbar .buttons { display: inline-flex; gap: 6px; }
.count { margin: 0 0 8px; font-size: 12px; }
details.file > summary .time { margin-left: auto; }
a.test { flex-wrap: wrap; row-gap: 2px; }
a.test .name { min-width: 0; }
a.test .path { color: var(--muted); }
a.test .where { display: block; color: var(--muted); font-size: 12px; }
a.test:focus-visible { outline-offset: -2px; }
.pill { white-space: nowrap; align-self: center; }
.meta .pill { margin-right: 4px; }
.pill.good { color: var(--good-text); } .pill.muted { color: var(--muted); }
.mini { display: inline-flex; gap: 1px; align-self: center; }
.mini i { display: block; width: 5px; height: 14px; border-radius: 1px; background: var(--skip); }
.mini i.passed { background: var(--good); } .mini i.failed { background: var(--bad); } .mini i.flaky { background: var(--flaky); }
.mini i.missing { background: transparent; box-shadow: inset 0 0 0 1px var(--line); }
details.desc { margin: 0; }
details.desc > summary { cursor: pointer; padding: 4px 12px 4px calc(16px + var(--d) * 16px); border-top: 1px solid var(--line); color: var(--muted); font-size: 13px; font-weight: 600; }
details.desc a.test { padding-left: calc(28px + var(--d) * 16px); }
details.desc details.desc a.test { padding-left: calc(44px + var(--d) * 16px); }
.flat { border: 1px solid var(--line); border-radius: 8px; overflow: hidden; }
.flat a.test:first-child { border-top: 0; }
.more { margin: 10px 0; }
.broken { margin: 0 0 12px; }

/* One test. */
.detail-top { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 16px; justify-content: space-between; }
.pager { display: flex; gap: 8px; align-items: center; font-size: 13px; }
.crumbs { font-size: 13px; margin-top: 8px; }
.test-title { margin-top: 2px; overflow-wrap: anywhere; }
.actions { display: flex; flex-wrap: wrap; gap: 8px; margin: 12px 0 0; align-items: center; }
a.editor { font-size: 13px; margin-left: 8px; }
.actions a.editor { margin-left: 0; display: inline-flex; padding: 3px 10px; border: 1px solid var(--line); border-radius: 6px; color: var(--fg); }
.diff { border: 1px solid var(--line); border-radius: 6px; margin: 0 0 8px; overflow: hidden; }
.diff-label { padding: 4px 10px; font-size: 12px; background: var(--panel); border-bottom: 1px solid var(--line); }
.diff-row { display: grid; grid-template-columns: 18px 76px minmax(0, 1fr); gap: 4px; padding: 4px 10px; align-items: baseline; }
.diff-row code { white-space: pre-wrap; overflow-wrap: anywhere; }
.diff-row .key { font-size: 12px; font-weight: 600; }
.diff-row.exp .sign, .diff-row.exp .key { color: var(--good-text); } .diff-row.rec .sign, .diff-row.rec .key { color: var(--bad-text); }
mark { color: inherit; border-radius: 2px; padding: 0 1px; }
mark.del { background: var(--goodbg); box-shadow: inset 0 -2px 0 var(--good-text); } mark.ins { background: var(--badbg); box-shadow: inset 0 -2px 0 var(--bad-text); }
.snapdiff { margin: 0 0 8px; border: 1px solid var(--line); border-radius: 6px; overflow: hidden; }
.snapdiff pre { border-radius: 0; }
.snapdiff .del { color: var(--good-text); } .snapdiff .ins { color: var(--bad-text); }
.source-head { display: flex; align-items: baseline; gap: 8px; margin: 12px 0 4px; }
.code-wrap { border: 1px solid var(--line); border-radius: 6px; overflow-x: auto; }
table.snippet tr.here { background: var(--badbg); box-shadow: inset 3px 0 0 var(--bad-text); }
details.stack { margin-top: 12px; } details.stack > summary { cursor: pointer; font-weight: 600; }
ol.frames { margin: 6px 0 0; padding-left: 24px; } ol.frames li { margin: 4px 0; } ol.frames details { margin: 4px 0; }
ol.attempts { margin: 0; padding-left: 20px; } ol.attempts li { margin: 6px 0; }
ul.plain { list-style: none; margin: 0; padding: 0; } ul.plain li { padding: 3px 0; }
ul.notes { margin: 10px 0 0; padding-left: 20px; } ul.notes li { margin: 2px 0; }
.strip .cell { cursor: default; } .strip .cell.missing { background: transparent; color: var(--muted); box-shadow: inset 0 0 0 1px var(--line); }
.strip .cell.now { box-shadow: 0 0 0 2px var(--surface), 0 0 0 4px var(--fg); }
.waterfall { display: grid; gap: 2px; }
.wf-row { display: grid; grid-template-columns: minmax(120px, 30%) minmax(0, 1fr) 64px; gap: 10px; align-items: center; font-size: 13px; }
.wf-name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.wf-track { position: relative; height: 18px; border-left: 1px solid var(--line); }
.wf-bar { position: absolute; top: 4px; height: 10px; min-width: 3px; background: var(--series); border-radius: 2px; }
.wf-bar:hover, .wf-bar:focus { outline: 2px solid var(--fg); outline-offset: 1px; }
.wf-row .time { text-align: right; }
.wf-axis .wf-track { border-left: 0; border-top: 1px solid var(--line); height: 16px; }
.wf-axis .wf-track span { position: absolute; top: 0; font-size: 11px; color: var(--muted); }
.wf-axis .wf-track span:nth-child(2) { transform: translateX(-50%); }
ul.logs li { display: block; }
ul.logs li pre { margin-top: 4px; white-space: pre-wrap; overflow-wrap: anywhere; }
.lv { font-size: 12px; font-weight: 600; } .lv.error { color: var(--bad-text); } .lv.warning { color: var(--flaky-text); }

/* Insights. */
.legend span span::before { content: none; }
.chart path.line { fill: none; stroke: var(--series); stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; }
.chart .dot { fill: var(--series); stroke: var(--surface); stroke-width: 2; }
.chart .cross { stroke: var(--muted); stroke-width: 1; }
.chart text.label { fill: var(--fg); font-weight: 600; }
.chart .hitarea:focus { outline: none; stroke: var(--accent); stroke-width: 1; }
details.group { border: 1px solid var(--line); border-radius: 8px; margin: 0 0 8px; padding: 0 12px; }
details.group > summary { cursor: pointer; padding: 8px 0; display: flex; gap: 10px; align-items: baseline; }
details.group pre { margin: 0 0 8px; } details.group ul { margin: 0 0 10px; }
.count-badge { min-width: 28px; text-align: center; padding: 0 6px; border-radius: 999px; background: var(--badbg); color: var(--bad-text); font-weight: 700; font-variant-numeric: tabular-nums; }
code.sig { overflow-wrap: anywhere; }
th.barcol, td.barcol { width: 22%; } td.barcol .hbar { height: 8px; }
dl.env { display: grid; grid-template-columns: max-content 1fr; gap: 6px 24px; margin: 0; }
dl.env dt { color: var(--muted); } dl.env dd { margin: 0; overflow-wrap: anywhere; }

/* The shortcuts. */
.overlay { position: fixed; inset: 0; background: rgba(0, 0, 0, .45); display: flex; align-items: center; justify-content: center; z-index: 30; padding: 16px; }
.overlay[hidden] { display: none; }
.dialog { background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 10px; padding: 16px 20px; max-width: 560px; width: 100%; box-shadow: 0 12px 40px rgba(0, 0, 0, .3); }
.dialog-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; }
.dialog-head h2 { margin: 0; }
table.keys td:first-child { white-space: nowrap; width: 1%; }

@media (max-width: 900px) {
  header, main { padding-left: 16px; padding-right: 16px; }
  .layout { grid-template-columns: minmax(0, 1fr); }
  .block { overflow-x: auto; }
  .side { position: static; max-height: 220px; }
  .toolbar input[type=search] { min-width: 0; max-width: none; width: 100%; flex-basis: 100%; }
  .wf-row { grid-template-columns: minmax(80px, 34%) minmax(0, 1fr) 52px; }
  .hero .value { font-size: 40px; }
  header .tools { margin-left: 0; }
  a.test .mini { display: none; }
}
@media (prefers-reduced-motion: reduce) { * { transition: none !important; animation: none !important; scroll-behavior: auto !important; } }
@media print {
  header nav.kinds, header .tools, nav.views, .side, .toolbar, .skip, .pager, .actions, .controls, button, #tip { display: none !important; }
  .layout { display: block; }
  details.file, .overview, .diff, details.group { break-inside: avoid; }
  a { color: inherit; }
  main { max-width: none; padding: 0; }
}
]==] .. `@media print \{ html:root, html:root:not([data-theme=light]), html:root[data-theme] \{ color-scheme: light;{LIGHT} } }\n`

return page
