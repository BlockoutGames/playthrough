--!strict
-- HttpService in a world. Keeps: JSONEncode and JSONDecode (through @lune/serde; a table with
-- both array and string keys, or a value JSON cannot hold, errors as on Roblox) and GenerateGUID
-- (random, braces by default). Does not claim requests (RequestAsync, GetAsync, PostAsync error
-- until stubbed), UrlEncode or Roblox's exact number formatting.

local serde = require("@lune/serde")
local Engine = require("../engine")

local JSON_TYPES = { ["nil"] = true, boolean = true, number = true, string = true, table = true }

-- Errors where Roblox's encoder would: mixed tables, functions, Instances, datatypes.
local function check(value: any, path: string)
	local kind = typeof(value)
	if not JSON_TYPES[kind] then
		error(`Can't convert to JSON: {path} is a {kind}`, 0)
	elseif kind == "table" then
		local strings, numbers = false, false
		for key, item in value do
			strings = strings or type(key) == "string"
			numbers = numbers or type(key) == "number"
			check(item, `{path}.{key}`)
		end
		if strings and numbers then
			error(`Can't convert to JSON: {path} has both array and string keys`, 0)
		end
	end
end

return function(engine: Engine.Engine)
	engine.builtin("HttpService", {
		JSONEncode = function(_, value: any): string
			check(value, "value")
			return serde.encode("json", value)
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
