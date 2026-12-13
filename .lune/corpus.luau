--!strict
-- lune run corpus -- <folder>...
--
-- Checks the coverage instrumenter against real code: instruments every .luau and .lua file
-- under each folder and confirms the result still compiles and has the same number of lines.
-- Files that do not compile to begin with are counted apart. Use it on a large game before
-- trusting a change to packages/cli/src/coverage.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local instrument = require("../packages/cli/src/coverage/instrument")

local folders = {}
for _, value in process.args do
	if value ~= "--" then
		table.insert(folders, value)
	end
end
assert(#folders > 0, "lune run corpus -- <folder>...")

local checked, invalid, statements = 0, 0, 0
local failures: { string } = {}

local function lineCount(text: string): number
	local _, count = string.gsub(text, "\n", "")
	return count
end

local function check(file: string)
	local source = fs.readFile(file)
	if not pcall(luau.compile, source) then
		invalid += 1
		return
	end
	checked += 1
	local result, problem = instrument.safe(source, file, luau.compile)
	if problem then
		table.insert(failures, `{file}: not instrumented: {problem}`)
		return
	end
	statements += #result.lines
	local compiled, reason = pcall(luau.compile, result.source)
	if not compiled then
		table.insert(failures, `{file}: instrumented code does not compile: {reason}`)
	elseif lineCount(result.source) ~= lineCount(source) then
		table.insert(failures, `{file}: the line count changed`)
	end
end

local function walk(folder: string)
	for _, name in fs.readDir(folder) do
		local full = `{folder}/{name}`
		if fs.isDir(full) then
			if name ~= ".git" and name ~= "node_modules" then
				walk(full)
			end
		elseif string.match(name, "%.luau?$") then
			check(full)
		end
	end
end

for _, folder in folders do
	walk(folder)
end
for _, failure in failures do
	print(failure)
end
print(
	`{checked} files instrumented ({statements} statement lines), {#failures} failed, {invalid} skipped (not valid Luau to begin with)`
)
process.exit(if #failures > 0 then 1 else 0)
