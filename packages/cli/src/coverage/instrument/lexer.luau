--!strict
-- Splits Luau source into tokens, with each token's byte offset and line, for the coverage
-- instrumenter. Comments and whitespace are dropped; strings (quoted, long and interpolated) are
-- single tokens, so nothing inside them is ever mistaken for code.

local lexer = {}

export type Kind = "name" | "keyword" | "number" | "string" | "symbol" | "eof"

export type Token = {
	kind: Kind,
	value: string,
	start: number, -- byte offset of the first character
	line: number,
}

local KEYWORDS = {
	["and"] = true,
	["break"] = true,
	["do"] = true,
	["else"] = true,
	["elseif"] = true,
	["end"] = true,
	["false"] = true,
	["for"] = true,
	["function"] = true,
	["if"] = true,
	["in"] = true,
	["local"] = true,
	["nil"] = true,
	["not"] = true,
	["or"] = true,
	["repeat"] = true,
	["return"] = true,
	["then"] = true,
	["true"] = true,
	["until"] = true,
	["while"] = true,
}

-- Longest first, so "..." wins over ".." and "..=" over "..".
local SYMBOLS = {
	"...",
	"..=",
	"//=",
	"..",
	"==",
	"~=",
	"<=",
	">=",
	"//",
	"+=",
	"-=",
	"*=",
	"/=",
	"%=",
	"^=",
	"->",
	"::",
}

local function countLines(text: string): number
	local _, count = string.gsub(text, "\n", "")
	return count
end

-- The end (inclusive) of a long bracket opened at `at` ("[", "=" * level, "["), or nil.
local function longBracketEnd(source: string, at: number): number?
	local equals = string.match(source, "^%[(=*)%[", at)
	if not equals then
		return nil
	end
	local close = "]" .. equals .. "]"
	local found = string.find(source, close, at + #equals + 2, true)
	if not found then
		error(`unfinished long string or comment at byte {at}`, 0)
	end
	return found + #close - 1
end

-- The end (inclusive) of a quoted string opening at `at`.
local function quotedEnd(source: string, at: number): number
	local quote = string.sub(source, at, at)
	local index = at + 1
	while index <= #source do
		local char = string.sub(source, index, index)
		if char == "\\" then
			index += 2
		elseif char == quote then
			return index
		elseif char == "\n" then
			break
		else
			index += 1
		end
	end
	error(`unfinished string at byte {at}`, 0)
end

local interpolatedEnd: (source: string, at: number) -> number

-- The end of the code inside an interpolation's braces, opened just before `at`: the matching "}".
local function braceEnd(source: string, at: number): number
	local depth = 0
	local index = at
	while index <= #source do
		local char = string.sub(source, index, index)
		if char == "'" or char == '"' then
			index = quotedEnd(source, index) + 1
		elseif char == "`" then
			index = interpolatedEnd(source, index) + 1
		elseif char == "[" and longBracketEnd(source, index) then
			index = (longBracketEnd(source, index) :: number) + 1
		elseif char == "-" and string.sub(source, index, index + 1) == "--" then
			local long = longBracketEnd(source, index + 2)
			index = if long then long + 1 else (string.find(source, "\n", index, true) or #source) + 1
		elseif char == "{" then
			depth += 1
			index += 1
		elseif char == "}" then
			if depth == 0 then
				return index
			end
			depth -= 1
			index += 1
		else
			index += 1
		end
	end
	error(`unfinished interpolation at byte {at}`, 0)
end

-- The end (inclusive) of an interpolated string opening at `at`.
function interpolatedEnd(source: string, at: number): number
	local index = at + 1
	while index <= #source do
		local char = string.sub(source, index, index)
		if char == "\\" then
			index += 2
		elseif char == "`" then
			return index
		elseif char == "{" then
			index = braceEnd(source, index + 1) + 1
		else
			index += 1
		end
	end
	error(`unfinished interpolated string at byte {at}`, 0)
end

function lexer.tokenize(source: string): { Token }
	local tokens: { Token } = {}
	local index = 1
	local line = 1
	local length = #source

	local function push(kind: Kind, finish: number)
		local value = string.sub(source, index, finish)
		table.insert(tokens, { kind = kind, value = value, start = index, line = line })
		line += countLines(value)
		index = finish + 1
	end

	-- A shebang line is not Luau.
	if string.sub(source, 1, 2) == "#!" then
		index = (string.find(source, "\n", 1, true) or length) + 1
		line = 2
	end

	while index <= length do
		local char = string.sub(source, index, index)
		if char == "\n" then
			line += 1
			index += 1
		elseif string.match(char, "%s") then
			index += 1
		elseif char == "-" and string.sub(source, index + 1, index + 1) == "-" then
			local long = longBracketEnd(source, index + 2)
			local finish = if long then long else (string.find(source, "\n", index, true) or length + 1) - 1
			line += countLines(string.sub(source, index, finish))
			index = finish + 1
		elseif string.match(char, "[%a_]") then
			local word = string.match(source, "^[%w_]+", index) :: string
			push(if KEYWORDS[word] then "keyword" else "name", index + #word - 1)
		elseif string.match(char, "%d") or (char == "." and string.match(source, "^%.%d", index)) then
			local number = string.match(source, "^0[xX][%x_]+", index)
				or string.match(source, "^0[bB][01_]+", index)
				or string.match(source, "^[%d_]*%.?[%d_]*[eE][%+%-]?[%d_]+", index)
				or string.match(source, "^[%d_]*%.?[%d_]*", index) :: string
			push("number", index + #number - 1)
		elseif char == "'" or char == '"' then
			push("string", quotedEnd(source, index))
		elseif char == "`" then
			push("string", interpolatedEnd(source, index))
		elseif char == "[" and longBracketEnd(source, index) then
			push("string", longBracketEnd(source, index) :: number)
		else
			local matched = char
			for _, symbol in SYMBOLS do
				if string.sub(source, index, index + #symbol - 1) == symbol then
					matched = symbol
					break
				end
			end
			push("symbol", index + #matched - 1)
		end
	end
	table.insert(tokens, { kind = "eof", value = "", start = length + 1, line = line })
	return tokens
end

return lexer
