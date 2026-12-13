--!strict
-- Which tests a run keeps beyond the path filters: one test by its full name (--test), or the
-- tests that failed in the last run of the same kind (--last-failed), read from the report
-- folder's data/<kind>.json. Both come out as exact full names per file, for the Runner's
-- `names`; a file with no entry runs whole (a file that failed to load has no tests to name).

local fs = require("@lune/fs")
local Protocol = require("../../../runtime/src/Shared/Protocol")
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

-- The spec files in the order a run takes them: as found (by path), or shuffled with `seed`
-- (a new seed when 0). Returns the seed used, or nil when not shuffled. The shuffle is its own
-- generator, so a seed gives the same order on every system.
function selection.order(specs: { discover.SpecFile }, order: string, seed: number): ({ discover.SpecFile }, number?)
	if order ~= "random" or #specs < 2 then
		return specs, nil
	end
	local used = if seed > 0 then seed else math.floor(os.clock() * 1e6 + os.time()) % 2147483646 + 1
	local state = used
	local function nextIndex(limit: number): number
		state = (state * 48271) % 2147483647 -- MINSTD
		return state % limit + 1
	end
	local shuffled = table.clone(specs)
	for i = #shuffled, 2, -1 do
		local j = nextIndex(i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	return shuffled, used
end

-- The spec files that focus on some tests with .only (test.only, describe.only, it.only) or
-- TestEZ's FOCUS (itFOCUS, describeFOCUS, FOCUS()), read from their text: [ci] forbidOnly fails
-- a CI run that has one.
function selection.focused(specs: { discover.SpecFile }): { string }
	local found = {}
	for _, spec in specs do
		local ok, text = pcall(fs.readFile, spec.file)
		if ok and (string.find(text, "[%w_]%.only%s*[%(\"']") or string.find(text, "FOCUS%s*[%(\"']")) then
			table.insert(found, spec.file)
		end
	end
	return found
end

-- Stops a run that `forbid`s focused specs ([ci] forbidOnly inside CI) when one uses .only.
function selection.refuseFocused(specs: { discover.SpecFile }, forbid: boolean)
	if not forbid then
		return
	end
	local focused = selection.focused(specs)
	if #focused > 0 then
		error(
			`{table.concat(focused, ", ")} focus with .only, which [ci] forbidOnly refuses inside CI: remove it, or set forbidOnly = false`,
			0
		)
	end
end

-- The number of failed tests so far, for [run] maxFailures and [unit] maxFailures.
function selection.failures(results: { Protocol.FileResult }): number
	local count = 0
	for _, result in results do
		if result.error then
			count += 1
		end
		for _, case in result.tests do
			if case.status == "failed" then
				count += 1
			end
		end
	end
	return count
end

return selection
