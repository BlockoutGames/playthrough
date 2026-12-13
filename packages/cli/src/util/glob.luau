--!strict
-- Globs for the ignore and exclude settings, matched against paths relative to the project with
-- forward slashes: `*` is any run of characters but `/`, `?` one of them, `**` any number of
-- folders (none included), and a pattern with no `/` matches a file name in any folder.

local glob = {}

local MAGIC = "[%^%$%(%)%%%.%[%]%+%-]"

local function split(text: string): { string }
	local parts = {}
	for part in string.gmatch(text, "[^/]+") do
		table.insert(parts, part)
	end
	return parts
end

-- One path segment against one glob segment (no `/` in either).
local function segment(pattern: string, name: string): boolean
	local converted = string.gsub(pattern, ".", function(character: string): string
		if character == "*" then
			return "[^/]*"
		elseif character == "?" then
			return "[^/]"
		elseif string.match(character, MAGIC) then
			return "%" .. character
		end
		return character
	end)
	return string.match(name, "^" .. converted .. "$") ~= nil
end

local function from(patterns: { string }, i: number, parts: { string }, j: number): boolean
	if i > #patterns then
		return j > #parts
	end
	if patterns[i] == "**" then
		for k = j, #parts + 1 do
			if from(patterns, i + 1, parts, k) then
				return true
			end
		end
		return false
	end
	return j <= #parts and segment(patterns[i], parts[j]) and from(patterns, i + 1, parts, j + 1)
end

function glob.match(pattern: string, path: string): boolean
	local patterns = split(pattern)
	if not string.find(pattern, "/", 1, true) then
		table.insert(patterns, 1, "**")
	end
	return from(patterns, 1, split(path), 1)
end

-- Whether `path` matches any of `patterns`.
function glob.any(patterns: { string }, path: string): boolean
	for _, pattern in patterns do
		if glob.match(pattern, path) then
			return true
		end
	end
	return false
end

return glob
