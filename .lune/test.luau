--!strict
-- lune run test [-- <filter>...]
--
-- Runs Playthrough's own unit specs (tests/**/*.spec.luau) in Lune, with Playthrough's own
-- `spec`, `test` and `expect`: the framework is tested with itself. Each spec file returns
-- `Playthrough.spec(function() ... end)`; options such as `clients` mean nothing here.
-- Exit code 1 when a test fails.

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local Playthrough = require("../src/runtime")
local Expect = require("../src/runtime/Expect")
local Spec = require("../src/runtime/Spec")

-- Lune has no global `task`; matchers that poll use the injectable clock.
Expect.clock = { now = os.clock, wait = task.wait }

local filters = {}
for _, value in process.args do
	if value ~= "--" then
		table.insert(filters, string.lower(value))
	end
end

local function wanted(file: string): boolean
	if #filters == 0 then
		return true
	end
	for _, filter in filters do
		if string.find(string.lower(file), filter, 1, true) then
			return true
		end
	end
	return false
end

local files: { string } = {}
local function walk(folder: string)
	for _, name in fs.readDir(folder) do
		local full = `{folder}/{name}`
		if fs.isDir(full) then
			walk(full)
		elseif string.match(name, "%.spec%.luau$") and wanted(full) then
			table.insert(files, full)
		end
	end
end
walk("tests")
table.sort(files)

local passed, failed = 0, 0
local failures: { string } = {}
for _, file in files do
	local ok, definition = pcall(require, `../{string.gsub(file, "%.luau$", "")}`)
	if not ok or type(definition) ~= "table" or definition.kind ~= "PlaythroughSpec" then
		failed += 1
		table.insert(failures, `{file}: {if ok then "does not return Playthrough.spec(...)" else tostring(definition)}`)
		continue
	end
	local collected = Spec.collect(definition)
	for _, case in collected.tests do
		if case.options.skip then
			continue
		end
		for _, hook in collected.hooks.beforeEach do
			hook(nil)
		end
		local caseOk, problem: any = xpcall(case.fn, function(message)
			local text = if type(message) == "table" and message.message then message.message else tostring(message)
			return text
		end, nil)
		for _, hook in collected.hooks.afterEach do
			hook(nil)
		end
		if caseOk then
			passed += 1
		else
			failed += 1
			table.insert(failures, `{file} › {case.name}\n    {problem}`)
		end
	end
end

for _, failure in failures do
	print(`FAIL {failure}`)
end
print(`{passed} passed, {failed} failed ({#files} spec files, Playthrough {Playthrough.version})`)
process.exit(if failed > 0 then 1 else 0)
