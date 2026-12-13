--!strict
-- The last runs of each kind, kept beside the report (data/history.json) so it can chart the
-- trend and find the flaky and the slow tests. Each run keeps its totals and each test's status
-- and time, under "<file> › <test>".

local Protocol = require("../../../runtime/src/Shared/Protocol")

local history = {}

history.KEEP = 30

export type Test = { status: string, seconds: number } -- status: passed, failed, flaky or skipped
export type Entry = {
	at: number,
	seconds: number,
	passed: number,
	failed: number,
	flaky: number,
	skipped: number,
	broken: number, -- spec files that did not run
	tests: { [string]: Test },
}
export type History = { [string]: { Entry } } -- kind -> runs, oldest first

function history.id(file: string, test: string): string
	return `{file} › {test}`
end

function history.status(test: Protocol.TestResult): string
	return if test.flaky then "flaky" else test.status
end

function history.entry(startedAt: number, seconds: number, results: { Protocol.FileResult }): Entry
	local entry: Entry =
		{ at = startedAt, seconds = seconds, passed = 0, failed = 0, flaky = 0, skipped = 0, broken = 0, tests = {} }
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

-- Adds a run of `kind`, dropping the oldest past `keep`.
function history.add(all: History, kind: string, entry: Entry, keep: number?)
	local runs = all[kind] or {}
	all[kind] = runs
	table.insert(runs, entry)
	while #runs > (keep or history.KEEP) do
		table.remove(runs, 1)
	end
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
