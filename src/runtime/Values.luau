--!strict
-- Pure helpers shared by the matchers: printing a value for a failure message, deep equality
-- with the first differing path, and text normalisation for locators. No Roblox APIs, so Lune
-- tests it directly.

local Values = {}

local MAX_DEPTH = 4

local function isArray(value: { [any]: any }): boolean
	local count = 0
	for _ in value do
		count += 1
	end
	return count == #value
end

-- A short, stable rendering of any value for messages: strings quoted, tables one line deep.
function Values.format(value: any, depth: number?): string
	local level = depth or 0
	local kind = typeof(value)
	if kind == "string" then
		return string.format("%q", value)
	elseif kind == "table" then
		if level >= MAX_DEPTH then
			return "{...}"
		end
		local parts = {}
		if isArray(value) then
			for _, item in ipairs(value) do
				table.insert(parts, Values.format(item, level + 1))
			end
		else
			local keys = {}
			for key in value do
				table.insert(keys, key)
			end
			table.sort(keys, function(a, b)
				return tostring(a) < tostring(b)
			end)
			for _, key in keys do
				local label = if type(key) == "string" and string.match(key, "^[%a_][%w_]*$")
					then key
					else `[{Values.format(key, level + 1)}]`
				table.insert(parts, `{label} = {Values.format(value[key], level + 1)}`)
			end
		end
		return `\{ {table.concat(parts, ", ")} }`
	end
	return tostring(value)
end

-- The path to the first difference between two values, or nil when they are deeply equal.
function Values.diff(actual: any, expected: any, path: string?): string?
	local here = path or ""
	if actual == expected then
		return nil
	end
	if type(actual) ~= "table" or type(expected) ~= "table" then
		-- NaN is the one value not equal to itself; two NaNs count as equal here.
		if actual ~= actual and expected ~= expected then
			return nil
		end
		return `{if here == "" then "value" else here}: got {Values.format(actual)}, expected {Values.format(expected)}`
	end
	for key, value in expected do
		local found = Values.diff(actual[key], value, `{here}.{tostring(key)}`)
		if found then
			return found
		end
	end
	for key, value in actual do
		if expected[key] == nil then
			return `{here}.{tostring(key)}: got {Values.format(value)}, expected nil`
		end
	end
	return nil
end

-- Text as a player reads it: whitespace runs collapsed to one space, ends trimmed.
function Values.normalize(text: string): string
	local collapsed = string.gsub(text, "%s+", " ")
	return string.match(collapsed, "^ ?(.-) ?$") :: string
end

export type TextQuery = { text: string, exact: boolean?, pattern: boolean? }

-- Whether `text` matches the query: by default a case-insensitive substring of the normalised
-- text; `exact` compares the whole normalised text, case and all; `pattern` is a Luau pattern.
function Values.textMatches(text: string, query: TextQuery): boolean
	local normalized = Values.normalize(text)
	if query.pattern then
		return string.find(normalized, query.text) ~= nil
	elseif query.exact then
		return normalized == Values.normalize(query.text)
	end
	return string.find(string.lower(normalized), string.lower(Values.normalize(query.text)), 1, true) ~= nil
end

return Values
