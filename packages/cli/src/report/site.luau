--!strict
-- The report folder (.playthrough/ by default):
--
--   index.html            the report, coverage included: open it, or run playthrough show-report
--   data/<kind>.json      the last run of each kind (unit, integration, end-to-end), for merge-reports
--   data/coverage-<kind>.json  the last coverage of each kind, shown until a run measures it again
--   data/history.json     the last runs of each kind, for the trend and the flaky tests
--
-- Each level writes its own kind, so one page shows them all.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local document = require("./document")
local history = require("./history")
local page = require("./page")
local paths = require("../util/paths")

local site = {}

local function decode(file: string): (boolean, any)
	return pcall(serde.decode, "json" :: "json", fs.readFile(file))
end

-- The project's name: its folder's.
function site.project(): string
	return string.match(process.cwd, "([^/\\]+)[/\\]*$") or "Playthrough"
end

function site.historyFile(folder: string): string
	return paths.join(folder, "data", "history.json")
end

-- The runs a folder holds: the documents in its data folder, by kind.
function site.runs(folder: string): page.Runs
	local runs: page.Runs = {}
	local data = paths.join(folder, "data")
	if not fs.isDir(data) then
		return runs
	end
	for _, name in fs.readDir(data) do
		if string.match(name, "%.json$") and name ~= "history.json" then
			local ok, value = decode(paths.join(data, name))
			if ok and document.check(value) then
				runs[value.kind] = value
			end
		end
	end
	return runs
end

function site.history(folder: string): history.History
	local file = site.historyFile(folder)
	if not fs.isFile(file) then
		return {}
	end
	local ok, value = decode(file)
	return history.read(if ok then value else nil)
end

-- [report] history and title, and [coverage] history; outputs.configure sets them for the run.
local keep: number? = nil
local keepCoverage: number? = nil
local title: string? = nil

function site.configure(report: { history: number, title: string? }, coverage: { history: number }?)
	keep = report.history
	title = report.title
	keepCoverage = if coverage then coverage.history else nil
end

local function coverageFile(folder: string, kind: string): string
	return paths.join(folder, "data", `coverage-{kind}.json`)
end

-- The runs to show: a run that measured no coverage shows the last coverage kept for its kind.
function site.shown(folder: string): page.Runs
	local runs = site.runs(folder)
	for kind, doc in runs do
		local file = coverageFile(folder, kind)
		if not doc.coverage and fs.isFile(file) then
			local ok, saved = decode(file)
			if ok and type(saved) == "table" and type(saved.coverage) == "table" then
				doc.coverage = saved.coverage
				doc.coverageFrom = tonumber(saved.startedAt)
			end
		end
	end
	return runs
end

-- Writes index.html from what the folder holds; returns its path.
function site.render(folder: string): string
	local index = paths.join(folder, "index.html")
	-- trace.html is written beside the report (report/trace.luau); link it only when it is there.
	local traceFile = if fs.isFile(paths.join(folder, "trace.html")) then "trace.html" else nil
	fs.writeFile(
		index,
		page.html(title or site.project(), site.shown(folder), site.history(folder), { traceFile = traceFile })
	)
	return index
end

-- Adds a run to the folder: its data, its place in the history, and the page again.
function site.write(folder: string, doc: document.Document): string
	local data = paths.join(folder, "data")
	if not fs.isDir(data) then
		fs.writeDir(data)
	end
	fs.writeFile(paths.join(data, `{doc.kind}.json`), serde.encode("json", doc))
	if doc.coverage then
		fs.writeFile(
			coverageFile(folder, doc.kind),
			serde.encode("json", { startedAt = doc.startedAt, coverage = doc.coverage })
		)
	end
	local past = site.history(folder)
	history.add(
		past,
		doc.kind,
		history.entry(doc.startedAt, doc.seconds, doc.results, document.summary(doc)),
		keep,
		keepCoverage
	)
	fs.writeFile(site.historyFile(folder), serde.encode("json", past))
	return site.render(folder)
end

-- The documents under `path`: a data file, or the run files in a folder and the folders inside it
-- (each shard's downloaded report). A file named directly must be a report; other JSON found in
-- a folder is passed over.
function site.find(path: string): { document.Document }
	local found = {}
	local function visit(at: string, named: boolean)
		if fs.isFile(at) then
			local ok, value = decode(at)
			local valid, reason: string? = false, "it is not JSON"
			if ok then
				valid, reason = document.check(value)
			end
			if valid then
				table.insert(found, value)
			elseif named then
				error(`{at} cannot be merged: {reason}`, 0)
			end
		elseif fs.isDir(at) then
			local names = fs.readDir(at)
			table.sort(names)
			for _, name in names do
				local inside = paths.join(at, name)
				if fs.isDir(inside) or (string.match(name, "%.json$") and name ~= "history.json") then
					visit(inside, false)
				end
			end
		else
			error(`{at} does not exist`, 0)
		end
	end
	visit(path, true)
	return found
end

return site
