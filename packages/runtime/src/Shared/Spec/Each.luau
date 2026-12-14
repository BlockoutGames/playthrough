--!strict
-- The rows of an each table, shared by `test.each` and Jest-Lua's `it.each` / `describe.each`.

local Values = require("../Assertions/Values")

local Each = {}

-- A row of an each table, as the arguments it gives: an array row is spread, anything else
-- (an object row, or a single value) is one argument.
function Each.argumentsOf(row: any): { any }
	if type(row) == "table" and (#row > 0 or next(row) == nil) then
		return row
	end
	return { row }
end

-- A name from an each template: %s %d %i %f %j %o %p take the next argument, %# the row's index,
-- %% a percent sign, and $key a field of an object row.
function Each.title(template: string, row: any, index: number): string
	local args = Each.argumentsOf(row)
	local position = 0
	local text = string.gsub(template, "%%([sdifjop#%%])", function(kind: string): string
		if kind == "%" then
			return "%"
		elseif kind == "#" then
			return tostring(index - 1)
		end
		position += 1
		local value = args[position]
		if kind == "s" then
			return tostring(value)
		elseif kind == "d" or kind == "i" then
			local number = tonumber(value)
			return if number then tostring(if number >= 0 then math.floor(number) else math.ceil(number)) else "NaN"
		elseif kind == "f" then
			return tostring(tonumber(value))
		end
		return Values.format(value)
	end)
	if type(row) == "table" and #row == 0 then
		text = string.gsub(text, "%$([%w_]+)", function(key: string): string
			local value = row[key]
			if value == nil then
				return "$" .. key
			end
			return if type(value) == "string" then value else Values.format(value)
		end)
	end
	return text
end

return Each
