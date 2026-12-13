--!strict
-- The HTML report (index.html in the report folder): one self-contained page with the data in it,
-- so it opens straight from disk, works offline and can be passed around as one file. Its script
-- (app.luau) draws its pages from the data: a dashboard; the tests, with each test's error,
-- source, attempts, trace, steps, logs and history; failures grouped by error; flaky tests;
-- performance; the history of the kept runs with a comparison; the coverage, with each file's
-- source; and the environment.

local process = require("@lune/process")
local serde = require("@lune/serde")
local document = require("./document")
local history = require("./history")
local icon = require("../util/icon")
local style = require("./style")
local summary = require("../coverage/summary")

local page = {}

export type Runs = { [string]: document.Document }
export type Options = {
	traceFile: string?, -- the trace page beside the report, when there is one
	root: string?, -- the project's folder, for links that open a file in an editor
	generatedAt: number?,
}

-- What the page needs of a document's coverage up front: the totals, the settings that colour and
-- judge them, and each file's numbers and lines not run. Without "html" in [coverage] formats the
-- page shows the totals only.
local function coverageView(doc: document.Document): any
	local result = document.summary(doc)
	local coverage = doc.coverage
	if not result or not coverage then
		return nil
	end
	local files = {}
	if coverage.html ~= false then
		for _, file in result.files do
			table.insert(files, {
				file = file.file,
				covered = file.covered,
				total = file.total,
				fc = file.functionsCovered,
				ft = #file.functions,
				bc = file.branchesCovered,
				bt = #file.branches,
				unrun = #file.missed,
				ranges = summary.ranges(file.missed, file.lines),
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
		minimums = coverage.minimums,
		watermarks = coverage.watermarks or { 50, 80 },
		html = coverage.html ~= false,
		files = files,
	}
end

-- What a file's view needs, built only when the file is opened: each statement line's count as
-- line, count pairs in one list, the functions, the branch arms and the source.
local function coverageDetails(doc: document.Document): { [string]: any }?
	local result = document.summary(doc)
	local coverage = doc.coverage
	if not result or not coverage or coverage.html == false then
		return nil
	end
	local out = {}
	for _, file in result.files do
		local counts = {}
		for _, line in file.lines do
			table.insert(counts, line)
			table.insert(counts, file.hits[line] or 0)
		end
		local arms = {}
		for _, arm in file.branches do
			table.insert(arms, { arm.line, arm.arm, arm.taken })
		end
		out[file.file] = { c = counts, f = file.functions, b = arms, s = coverage.sources[file.file] or "" }
	end
	return out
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
	-- with coverage: lines, functions and branches as covered, total, and per name in `files`
	-- its lines covered, total (-1, -1 when the run did not measure it)
	c: { l: { number }, f: { number }, b: { number }, n: { number } }?,
}
export type CompactHistory = { ids: { string }, files: { string }, runs: { CompactRun } }

-- A kind's history as the page carries it: each test's id once, and per run one letter and one
-- time per id, so 30 runs of 2,000 tests stay a few hundred kilobytes.
function page.compact(runs: { history.Entry }): CompactHistory
	local ids, seen, files, measured = {}, {}, {}, {}
	for _, run in runs do
		for id in run.tests do
			if not seen[id] then
				seen[id] = true
				table.insert(ids, id)
			end
		end
		for file in (if run.coverage then run.coverage.files else {}) :: { [string]: any } do
			if not measured[file] then
				measured[file] = true
				table.insert(files, file)
			end
		end
	end
	table.sort(ids)
	table.sort(files)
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
		local coverage = run.coverage
		local c = nil
		if coverage then
			local n = table.create(#files * 2, -1)
			for index, file in files do
				local pair = coverage.files[file]
				if pair then
					n[index * 2 - 1], n[index * 2] = pair[1], pair[2]
				end
			end
			c = { l = coverage.l, f = coverage.f, b = coverage.b, n = n }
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
			c = c,
		})
	end
	return { ids = ids, files = files, runs = out }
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
	local function encode(value: any): string
		return (string.gsub(serde.encode("json", value), "<", "\\u003c"))
	end
	local data = encode(page.model(project, runs, past, options))
	-- Each file's source and counts sit apart from the rest, read only when a file is opened, so a
	-- big project's source does not slow the first draw.
	local details, any = {}, false
	for kind, doc in runs do
		details[kind] = coverageDetails(doc)
		any = any or details[kind] ~= nil
	end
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
		if any then `<script id="playthrough-coverage" type="application/json">{encode(details)}</script>` else "",
		`<script>{page.SCRIPT}</script>`,
		"</body></html>",
	}, "\n")
end

page.HELP = table.concat({
	'<div id="help" class="overlay" hidden><div class="dialog" role="dialog" aria-modal="true" aria-labelledby="help-title">',
	'<div class="dialog-head"><h2 id="help-title">Keyboard shortcuts</h2><button type="button" class="small" data-close>Close <kbd>Esc</kbd></button></div>',
	'<table class="list keys"><tbody>',
	"<tr><td><kbd>/</kbd></td><td>Search the tests, the logs of the open test, or the covered files</td></tr>",
	"<tr><td><kbd>1</kbd> … <kbd>8</kbd></td><td>Go to a page: Dashboard, Tests, Failures and on along the top</td></tr>",
	"<tr><td><kbd>j</kbd> <kbd>k</kbd></td><td>Next and previous test or covered file, in the list or when one is open</td></tr>",
	"<tr><td><kbd>n</kbd> <kbd>p</kbd></td><td>Next and previous lines not run, in a covered file</td></tr>",
	"<tr><td><kbd>f</kbd></td><td>Show only the failures, or everything again</td></tr>",
	"<tr><td><kbd>Esc</kbd></td><td>Close the open test or file; leave a search box; close this</td></tr>",
	"<tr><td><kbd>?</kbd></td><td>Show or hide these shortcuts</td></tr>",
	"<tr><td><kbd>←</kbd> <kbd>→</kbd></td><td>Along a trend chart, when it has focus</td></tr>",
	"<tr><td><kbd>↑</kbd> <kbd>↓</kbd></td><td>Through a trace's commands</td></tr>",
	"</tbody></table></div></div>",
})

page.SCRIPT = require("./app")

return page
