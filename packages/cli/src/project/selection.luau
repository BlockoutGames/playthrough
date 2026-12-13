--!strict
-- Which tests a run keeps beyond the path filters: one test by its full name (--test), or the
-- tests that failed in the last run of the same kind (--last-failed), read from the report
-- folder's data/<kind>.json. Both come out as exact full names per file, for the Runner's
-- `names`; a file with no entry runs whole (a file that failed to load has no tests to name).

local discover = require("./discover")
local document = require("../report/document")

local selection = {}

export type Chosen = {
	specs: { discover.SpecFile },
	names: { [string]: { string } }?, -- file -> the tests to run in it; nil: every test runs
	empty: string?, -- set when nothing is left to run, saying why
}

-- The failed tests of a run, by file; a file that did not load maps to false (run it whole).
function selection.failed(doc: document.Document): { [string]: { string } | false }
	local byFile: { [string]: { string } | false } = {}
	for _, file in doc.results do
		if file.error and #file.tests == 0 then
			byFile[file.file] = false
		end
		for _, test in file.tests do
			if test.status == "failed" then
				local list = byFile[file.file] or {}
				table.insert(list :: { string }, test.name)
				byFile[file.file] = list
			end
		end
	end
	return byFile
end

function selection.choose(
	specs: { discover.SpecFile },
	test: string?,
	lastFailed: boolean,
	last: document.Document?
): Chosen
	if test and lastFailed then
		error("--test and --last-failed cannot be used together", 0)
	end
	if test then
		local names = {}
		for _, spec in specs do
			names[spec.file] = { test }
		end
		return { specs = specs, names = names }
	end
	if not lastFailed then
		return { specs = specs }
	end
	if not last then
		return { specs = {}, empty = "there is no earlier run in the report folder to take failures from" }
	end
	local failed = selection.failed(last)
	local kept: { discover.SpecFile }, names: { [string]: { string } } = {}, {}
	for _, spec in specs do
		local tests = failed[spec.file]
		if tests ~= nil then
			table.insert(kept, spec)
			if type(tests) == "table" then
				names[spec.file] = tests
			end
		end
	end
	if #kept == 0 then
		return { specs = {}, empty = "no test failed in the last run" }
	end
	return { specs = kept, names = names }
end

return selection
