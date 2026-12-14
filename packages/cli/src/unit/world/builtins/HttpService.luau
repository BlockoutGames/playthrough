--!strict
-- HttpService in a world. Keeps: JSONEncode and JSONDecode (through @lune/serde; a table with a
-- first item is an array of its items up to the first nil, other keys dropped, as on Roblox; a
-- value JSON cannot hold errors) and GenerateGUID
-- (random, braces by default). Does not claim requests (RequestAsync, GetAsync, PostAsync error
-- until stubbed), UrlEncode or Roblox's exact number formatting.

local serde = require("@lune/serde")
local Engine = require("../engine")

local JSON_TYPES = { ["nil"] = true, boolean = true, number = true, string = true, table = true }

-- The value Roblox's encoder writes: a table with a first item is the array of its items up to
-- the first nil (other keys dropped); functions, Instances and datatypes error.
local function encodable(value: any, path: string): any
	local kind = typeof(value)
	if not JSON_TYPES[kind] then
		error(`Can't convert to JSON: {path} is a {kind}`, 0)
	elseif kind ~= "table" then
		return value
	end
	local out = {}
	if value[1] ~= nil then
		for index, item in ipairs(value) do
			out[index] = encodable(item, `{path}[{index}]`)
		end
	else
		for key, item in value do
			out[key] = encodable(item, `{path}.{key}`)
		end
	end
	return out
end

return function(engine: Engine.Engine)
	engine.builtin("HttpService", {
		JSONEncode = function(_, value: any): string
			return serde.encode("json", encodable(value, "value"))
		end,
		JSONDecode = function(_, text: string): any
			local ok, value = pcall(serde.decode, "json" :: "json", text)
			if not ok then
				error(`Can't parse JSON: {value}`, 2)
			end
			return value
		end,
		GenerateGUID = function(_, braces: boolean?): string
			local guid = string.gsub("xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx", "[xy]", function(digit: string): string
				local value = if digit == "x" then math.random(0, 15) else math.random(8, 11)
				return string.format("%X", value)
			end)
			return if braces == false then guid else `\{{guid}\}`
		end,
	})
end
