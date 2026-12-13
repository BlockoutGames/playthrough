--!strict
-- lune run schema
--
-- Writes, from the settings table in packages/cli/src/config/options.luau, the JSON schema of
-- playthrough.toml that the VS Code extension validates the file with, and the table of every
-- setting in docs/reference/configuration.md. tests/cli/config/options.spec.luau fails when either disagrees with
-- the table, so run this after changing a setting.

local fs = require("@lune/fs")
local options = require("../packages/cli/src/config/options")

local OUT = "packages/vscode/schemas/playthrough.schema.json"
local DOCS = "docs/reference/configuration.md"
local START, FINISH = "<!-- settings:start -->", "<!-- settings:end -->"

-- JSON with sorted keys and tabs, so the file only changes when a setting does.
local function encode(value: any, indent: string): string
	if type(value) == "table" then
		local inner = indent .. "\t"
		if #value > 0 or next(value) == nil then
			local items = {}
			for _, item in value do
				table.insert(items, encode(item, inner))
			end
			if #items == 0 then
				return "[]"
			end
			return "[" .. table.concat(items, ", ") .. "]"
		end
		local keys = {}
		for key in value do
			table.insert(keys, key)
		end
		table.sort(keys)
		local parts = {}
		for _, key in keys do
			table.insert(parts, `{inner}{encode(key, inner)}: {encode(value[key], inner)}`)
		end
		return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
	elseif type(value) == "string" then
		local escaped = string.gsub(value, '[%c"\\]', function(character: string): string
			local known = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t" }
			return known[character] or string.format("\\u%04x", string.byte(character))
		end)
		return '"' .. escaped .. '"'
	end
	return tostring(value)
end

local text = encode(options.schema(), "") .. "\n"
fs.writeFile(OUT, text)
print(`wrote {OUT}`)

local docs = fs.readFile(DOCS)
local before = string.find(docs, START, 1, true)
local after = string.find(docs, FINISH, 1, true)
assert(before and after, `{DOCS} has lost its {START} and {FINISH} markers`)
fs.writeFile(DOCS, string.sub(docs, 1, before + #START) .. "\n" .. options.markdown() .. string.sub(docs, after))
print(`wrote the settings table in {DOCS}`)
