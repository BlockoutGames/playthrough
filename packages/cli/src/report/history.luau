--!strict
-- The last runs of each kind, kept beside the report (data/history.json) so it can chart the
-- trend and find the flaky and the slow tests. Each run keeps its totals and each test's status
-- and time, under "<file> › <test>", and with --coverage its coverage totals and each file's
-- lines, for the Coverage page's trend and comparisons.

local Protocol = require("../../../runtime/src/Shared/Protocol")
local summary = require("../coverage/summary")

local history = {}

history.KEEP = 30

export type Test = { status: string, seconds: number } -- status: passed, failed, flaky or skipped
-- Lines, functions and branches as { covered, total }, and each file's lines the same way.
export type Coverage = { l: { number }, f: { number }, b: { number }, files: { [string]: { number } } }
export type Entry = {
	at: number,
	seconds: number,
	passed: number,
	failed: number,
	flaky: number,
	skipped: number,
	broken: number, -- spec files that did not run
	tests: { [string]: Test },
	coverage: Coverage?,
}
export type History = { [string]: { Entry } } -- kind -> runs, oldest first

function history.id(file: string, test: string): string
	return `{file} › {test}`
end

function history.status(test: Protocol.TestResult): string
	return if test.flaky then "flaky" else test.status
end

function history.coverage(result: summary.Summary): Coverage
	local files = {}
	for _, file in result.files do
		files[file.file] = { file.covered, file.total }
	end
	return {
		l = { result.covered, result.total },
		f = { result.functionsCovered, result.functionsTotal },
		b = { result.branchesCovered, result.branchesTotal },
		files = files,
	}
end

function history.entry(
	startedAt: number,
	seconds: number,
	results: { Protocol.FileResult },
	coverage: summary.Summary?
): Entry
	local entry: Entry = {
		at = startedAt,
		seconds = seconds,
		passed = 0,
		failed = 0,
		flaky = 0,
		skipped = 0,
		broken = 0,
		tests = {},
		coverage = if coverage then history.coverage(coverage) else nil,
	}
	for _, file in results do
		if file.error then
			entry.broken += 1
		end
		for _, test in file.tests do
			local status = history.status(test)
			local key = status :: "passed" | "failed" | "flaky" | "skipped"
			entry[key] += 1
			entry.tests[history.id(file.file, test.name)] = { status = status, seconds = test.seconds }
		end
	end
	return entry
end

-- Adds a run of `kind`, dropping the oldest past `keep`, and the coverage of all but the last
-- `keepCoverage` runs that have it ([coverage] history).
function history.add(all: History, kind: string, entry: Entry, keep: number?, keepCoverage: number?)
	local runs = all[kind] or {}
	all[kind] = runs
	table.insert(runs, entry)
	while #runs > (keep or history.KEEP) do
		table.remove(runs, 1)
	end
	local seen = 0
	for index = #runs, 1, -1 do
		if runs[index].coverage then
			seen += 1
			if seen > (keepCoverage or history.KEEP) then
				runs[index].coverage = nil
			end
		end
	end
end

-- The coverage of the latest run that has it, to compare a new run with.
function history.lastCoverage(runs: { Entry }?): Coverage?
	for index = #(runs or {}), 1, -1 do
		local coverage = (runs :: { Entry })[index].coverage
		if type(coverage) == "table" and type(coverage.l) == "table" and type(coverage.files) == "table" then
			return coverage
		end
	end
	return nil
end

-- A decoded history.json, or an empty history when it is missing or not one.
function history.read(value: any): History
	local all: History = {}
	if type(value) ~= "table" then
		return all
	end
	for kind, runs in value do
		if type(kind) == "string" and type(runs) == "table" then
			local kept = {}
			for _, run in runs do
				if type(run) == "table" and type(run.at) == "number" and type(run.tests) == "table" then
					table.insert(kept, run)
				end
			end
			all[kind] = kept
		end
	end
	return all
end

return history
