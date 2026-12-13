--!strict
-- playthrough config: every setting as this project resolves it, in playthrough.toml's own form,
-- each with where its value came from (the default, the file, or an environment variable).

local args = require("../util/args")
local config = require("../project/config")
local options = require("../project/options")

local function shown(value: any): string
	if type(value) == "table" then
		local parts = {}
		for _, item in value do
			table.insert(parts, if type(item) == "string" then string.format("%q", item) else tostring(item))
		end
		return `[{table.concat(parts, ", ")}]`
	elseif type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local showConfig = {}

-- The text `playthrough config` prints for `settings`.
function showConfig.text(settings: config.Config): string
	local lines = {}
	for _, section in options.SECTIONS do
		if section.name ~= "" then
			table.insert(lines, "")
			table.insert(lines, `[{section.name}]`)
		end
		local values: any = if section.name == "" then settings else (settings :: any)[section.name]
		for _, field in section.fields do
			local key = if section.name == "" then field.key else `{section.name}.{field.key}`
			local value = values[field.key]
			local source = settings.sources[key]
			local line = if value == nil then `# {field.key} (not set)` else `{field.key} = {shown(value)}`
			table.insert(lines, `{line}{string.rep(" ", math.max(1, 40 - #line))}# {source or "default"}`)
		end
	end
	return table.concat(lines, "\n")
end

return {
	name = "config",
	usage = "config",
	summary = "Show every setting as this project resolves it, and where each came from",
	options = { "config" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		print(showConfig.text(settings))
		return 0
	end,
	text = showConfig.text,
}
