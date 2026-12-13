--!strict
-- JSON for the MCP server: one line per message, objects with sorted keys. Lune's own encoder
-- cannot tell an empty list from an empty object; here an empty table is a list, and
-- json.object() marks one that is an object ({} for `capabilities.tools`, an empty schema).

local serde = require("@lune/serde")

local json = {}

local OBJECT = table.freeze({})

function json.object(value: { [string]: any }?): { [string]: any }
	return setmetatable(value or {}, OBJECT) :: any
end

local function encode(value: any, out: { string })
	local kind = type(value)
	if value == nil then
		table.insert(out, "null")
	elseif kind == "boolean" then
		table.insert(out, tostring(value))
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			table.insert(out, "null")
		elseif value % 1 == 0 and math.abs(value) < 2 ^ 53 then
			table.insert(out, string.format("%d", value))
		else
			table.insert(out, string.format("%.14g", value))
		end
	elseif kind == "string" then
		table.insert(out, serde.encode("json", value))
	elseif kind == "table" then
		if getmetatable(value) ~= OBJECT and (next(value) == nil or value[1] ~= nil) then
			table.insert(out, "[")
			for index = 1, #value do
				if index > 1 then
					table.insert(out, ",")
				end
				encode(value[index], out)
			end
			table.insert(out, "]")
		else
			local keys = {}
			for key in value do
				table.insert(keys, tostring(key))
			end
			table.sort(keys)
			table.insert(out, "{")
			for index, key in keys do
				if index > 1 then
					table.insert(out, ",")
				end
				table.insert(out, serde.encode("json", key))
				table.insert(out, ":")
				local item = value[key]
				if item == nil then
					item = value[tonumber(key)]
				end
				encode(item, out)
			end
			table.insert(out, "}")
		end
	else
		table.insert(out, serde.encode("json", tostring(value)))
	end
end

function json.encode(value: any): string
	local out = {}
	encode(value, out)
	return table.concat(out)
end

function json.decode(text: string): any
	return serde.decode("json", text)
end

return json
