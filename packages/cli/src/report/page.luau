--!strict
-- The HTML report (index.html in the report folder): one self-contained page with the data in it,
-- so it opens straight from disk, works offline and can be passed around as one file. Its script
-- (app.luau) draws its pages from the data: a dashboard; the tests, with each test's error,
-- source, attempts, trace, steps, logs and history; failures grouped by error; flaky tests;
-- performance; the history of the kept runs with a comparison; the coverage, when no coverage
-- site was written; and the environment.

local process = require("@lune/process")
local serde = require("@lune/serde")
local document = require("./document")
local history = require("./history")
local icon = require("../util/icon")
local style = require("./style")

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
		`<style>{style.SHARED}{style.REPORT}</style></head><body>`,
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
	"<tr><td><kbd>1</kbd> … <kbd>8</kbd></td><td>Go to a page: Dashboard, Tests, Failures and on along the top</td></tr>",
	"<tr><td><kbd>j</kbd> <kbd>k</kbd></td><td>Next and previous test, in the list or in a test</td></tr>",
	"<tr><td><kbd>f</kbd></td><td>Show only the failures, or everything again</td></tr>",
	"<tr><td><kbd>Esc</kbd></td><td>Close the open test; leave a search box; close this</td></tr>",
	"<tr><td><kbd>?</kbd></td><td>Show or hide these shortcuts</td></tr>",
	"<tr><td><kbd>←</kbd> <kbd>→</kbd></td><td>Along a trend chart, when it has focus</td></tr>",
	"<tr><td><kbd>↑</kbd> <kbd>↓</kbd></td><td>Through a trace's commands</td></tr>",
	"</tbody></table></div></div>",
})

page.SCRIPT = require("./app")

return page
