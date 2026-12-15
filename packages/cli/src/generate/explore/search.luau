--!strict
-- New arguments from ones that ran: each number, string and table of a kept call changed one way
-- at a time, with the constants the module's own source compares against (its numbers and the
-- ones either side, its short strings). A changed call is kept only when it reaches code no kept
-- call reached, so the search follows the module's branches (EvoSuite's and Pynguin's archive,
-- without the genetic machinery).

local luau = require("@lune/luau")
local lexer = require("../../coverage/instrument/lexer")
local literal = require("./literal")

local search = {}

export type Constants = {
	numbers: { number },
	strings: { string },
	exact: { [number]: boolean }, -- the numbers the source itself holds, without their neighbours
}

local MAX_NUMBERS, MAX_STRINGS = 16, 16
local CHARACTERS = { " ", "\n", "1", '"', "'", ",", ".", "-", "(", "[", "{", "/", "\\" }

-- The numbers (each, and one either side), short strings and table field names the module's
-- source holds.
function search.constants(source: string): Constants
	local numbers, strings, exact = {}, {}, {}
	local seenNumbers, seenStrings = {}, {}
	local function addNumber(value: number)
		if value == value and math.abs(value) < 1e9 and not seenNumbers[value] then
			seenNumbers[value] = true
			table.insert(numbers, value)
		end
	end
	local tokens = lexer.tokenize(source)
	for index, token in tokens do
		local before, after = tokens[index - 1], tokens[index + 1]
		if token.kind == "name" and before and (before.value == "{" or before.value == ",") and after.value == "=" then
			-- A table's field name (`{ tests = true }`): a key the module may look a string up by.
			if not seenStrings[token.value] then
				seenStrings[token.value] = true
				table.insert(strings, token.value)
			end
		elseif token.kind == "number" then
			local value = tonumber(token.value)
			if value then
				exact[value] = true
				addNumber(value)
				addNumber(value - 1)
				addNumber(value + 1)
			end
		elseif token.kind == "string" and string.match(token.value, "^[\"']") then
			local plain, text = search.value(token.value)
			if plain and #text <= 24 and not seenStrings[text] then
				seenStrings[text] = true
				table.insert(strings, text)
			end
		end
	end
	-- Punctuation and spaces first: the delimiters and markers a parser branches on ("--", "\n").
	local function word(text: string): boolean
		return string.match(text, "^[%w_]*$") ~= nil
	end
	local order = {}
	for index, text in strings do
		order[text] = index
	end
	table.sort(strings, function(a, b)
		if word(a) ~= word(b) then
			return not word(a)
		end
		return order[a] < order[b]
	end)
	-- The smallest first: bounds near zero decide the most branches.
	table.sort(numbers, function(a, b)
		return math.abs(a) < math.abs(b) or (math.abs(a) == math.abs(b) and a < b)
	end)
	return {
		numbers = { table.unpack(numbers, 1, math.min(#numbers, MAX_NUMBERS)) },
		strings = { table.unpack(strings, 1, math.min(#strings, MAX_STRINGS)) },
		exact = exact,
	}
end

-- A value of the argument's code, when it is plain data (numbers, strings, tables of them).
function search.value(code: string): (boolean, any)
	local ran, value = pcall(function()
		return luau.load(`return {code}`, { environment = { string = string, math = math } })()
	end)
	if not ran or not literal.plain(value) then
		return false, nil
	end
	return true, value
end

-- How many tables deep a plain value goes.
local function deepest(value: any): number
	if type(value) ~= "table" then
		return 0
	end
	local most = 0
	for _, item in value do
		most = math.max(most, deepest(item))
	end
	return most + 1
end

-- Each value one change away from `value`, without duplicates, and none over four tables deep
-- (changes of changes would nest further each round).
function search.variants(value: any, constants: Constants, depth: number?): { any }
	local out, seen = {}, {}
	local function add(candidate: any)
		local text = literal.write(candidate)
		if text and not seen[text] and candidate ~= value and deepest(candidate) <= 4 then
			seen[text] = true
			table.insert(out, candidate)
		end
	end
	local level = depth or 0
	local kind = type(value)
	if kind == "number" then
		for _, each in { 0, value + 1, value - 1, -value, value * 2 } do
			add(each)
		end
		for _, each in constants.numbers do
			add(each)
		end
	elseif kind == "string" then
		add("")
		for _, each in constants.strings do
			add(each)
		end
		if #value <= 100 then
			-- The constants one after another, and the characters text formats turn on, as text the
			-- module parses; the source's own first.
			for _, each in constants.strings do
				add(value .. each)
			end
			for _, each in CHARACTERS do
				add(value .. each)
			end
		end
	elseif kind == "boolean" then
		add(not value)
	elseif kind == "table" and getmetatable(value) == nil and level < 3 then
		if next(value) ~= nil then
			add({})
		else
			-- A list, then maps keyed by the source's words: the keys it looks up.
			add({ 1 })
			add({ "text" })
			add({ text = 1 })
			local maps = 0
			for _, each in constants.strings do
				if maps < 6 and string.match(each, "^[%a_][%w_]*$") then
					maps += 1
					add({ [each] = {} })
				end
			end
		end
		if #value > 0 then
			add({ table.unpack(value, 1, #value - 1) })
			local longer = table.clone(value)
			table.insert(longer, value[1])
			add(longer)
		end
		local keys = {}
		for key in value do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		-- The fields take turns, so a wide record has each field changed before the list is cut.
		local byKey, longest = {}, 0
		for _, key in keys do
			local list = {}
			if type(key) == "string" then
				local dropped = table.clone(value)
				dropped[key] = nil
				table.insert(list, dropped)
			end
			for _, inner in search.variants(value[key], constants, level + 1) do
				local changed = table.clone(value)
				changed[key] = inner
				table.insert(list, changed)
			end
			table.insert(byKey, list)
			longest = math.max(longest, #list)
		end
		for turn = 1, longest do
			for _, list in byKey do
				if list[turn] ~= nil then
					add(list[turn])
				end
			end
		end
	end
	return out
end

return search
