--!strict
-- The source around each failure, read from disk when the run's document is written, so the
-- report shows the failing line in its context even after the file changes. A snippet is kept
-- for the line a failed test came from and for the project files its error's stack names.

local fs = require("@lune/fs")
local Protocol = require("../../../runtime/src/Shared/Protocol")

local source = {}

source.CONTEXT = 4 -- lines kept above and below the failing line
source.MAX = 200 -- snippets per run, so a run of thousands of failures stays small
source.WIDTH = 400 -- characters kept of a long line

export type Snippet = { start: number, lines: { string } }
export type Snippets = { [string]: Snippet } -- "<file>:<line>" -> snippet

-- The lines around `line` (1-based) of `lines`, or nil when it is past the end.
function source.snippet(lines: { string }, line: number): Snippet?
	if line < 1 or line > #lines then
		return nil
	end
	local first, last = math.max(1, line - source.CONTEXT), math.min(#lines, line + source.CONTEXT)
	local kept = {}
	for index = first, last do
		local text = string.gsub(lines[index], "\r$", "")
		table.insert(kept, if #text > source.WIDTH then string.sub(text, 1, source.WIDTH) .. "…" else text)
	end
	return { start = first, lines = kept }
end

-- The project files and lines an error's stack names, as "file:line", in order, once each.
function source.frames(text: string): { string }
	local found, seen = {}, {}
	for file, line in string.gmatch(text, "([%w_%-%./\\]+%.luau?):(%d+)") do
		local key = `{string.gsub(file, "\\", "/")}:{line}`
		if not seen[key] then
			seen[key] = true
			table.insert(found, key)
		end
	end
	return found
end

-- The snippets of every failed test of a run.
function source.collect(results: { Protocol.FileResult }): Snippets
	local snippets: Snippets = {}
	local count = 0
	local files: { [string]: { string } } = {} -- each file read once; {} when it cannot be read
	local function add(file: string, line: number)
		local key = `{file}:{line}`
		-- Only files inside the project: a relative path that does not climb out of it.
		if
			count >= source.MAX
			or snippets[key]
			or string.find(file, "..", 1, true)
			or string.sub(file, 1, 1) == "/"
		then
			return
		end
		local lines = files[file]
		if lines == nil then
			local ok, text = pcall(fs.readFile, file)
			lines = if ok and fs.isFile(file) then string.split(text, "\n") else {}
			files[file] = lines
		end
		local snippet = source.snippet(lines, line)
		if snippet then
			snippets[key] = snippet
			count += 1
		end
	end
	for _, file in results do
		for _, test in file.tests do
			if test.status == "failed" then
				if test.line then
					add(file.file, test.line)
				end
				for index, frame in source.frames(test.error or "") do
					if index > 3 then
						break
					end
					local path, line = string.match(frame, "^(.*):(%d+)$")
					if path and line then
						add(path, tonumber(line) :: number)
					end
				end
			end
		end
	end
	return snippets
end

return source
