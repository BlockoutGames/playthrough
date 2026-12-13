--!strict
-- Instruments every file coverage measures, before a run: files no test loads still count, as
-- not covered. A file that cannot be instrumented is left as it is, with a warning.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local stdio = require("@lune/stdio")
local glob = require("../util/glob")
local instrument = require("./instrument")
local summary = require("./summary")

local prepare = {}

export type Prepared = { [string]: instrument.Result } -- file -> instrumented source and lines

-- The files under `include`, less those matching an `exclude` glob, instrumented.
function prepare.files(include: { string }, exclude: { string }?, expressions: boolean?): Prepared
	local prepared: Prepared = {}
	for _, file in summary.files(include) do
		if exclude and glob.any(exclude, file) then
			continue
		end
		local result, problem = instrument.safe(fs.readFile(file), file, luau.compile, expressions)
		if problem then
			stdio.ewrite(`playthrough: coverage skips {file}: {problem}\n`)
		else
			prepared[file] = result
		end
	end
	return prepared
end

-- The statement lines of each prepared file, for summary.build.
function prepare.lines(prepared: Prepared): { [string]: { number } }
	local lines = {}
	for file, result in prepared do
		lines[file] = result.lines
	end
	return lines
end

-- The functions of each prepared file, for summary.build.
function prepare.functions(prepared: Prepared): summary.Functions
	local functions = {}
	for file, result in prepared do
		functions[file] = result.functions
	end
	return functions
end

-- The `if` arms of each prepared file, for summary.build.
function prepare.branches(prepared: Prepared): summary.Branches
	local branches = {}
	for file, result in prepared do
		branches[file] = result.branches
	end
	return branches
end

return prepare
