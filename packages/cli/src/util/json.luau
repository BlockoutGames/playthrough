--!strict
-- JSON for other programs to read. Lune writes an empty table as `{}`; under the keys that are
-- always lists it means `[]`, so it is written that way.

local serde = require("@lune/serde")

local LISTS = {
	tests = true,
	logs = true,
	steps = true,
	trace = true,
	files = true,
	members = true,
	params = true,
	types = true,
	specs = true,
}

local json = {}

local function list(key: string, space: string): string?
	return if LISTS[key] then `"{key}":{space}[]` else nil
end

function json.encode(value: any, pretty: boolean?): string
	return (string.gsub(serde.encode("json", value, pretty), '"(%w+)":(%s*){}', list :: any))
end

return json
