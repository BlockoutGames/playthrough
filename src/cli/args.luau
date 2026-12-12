--!strict
-- Command-line parsing: a command, positional filters, and --flags with or without a value
-- (`--workers 2`, `--workers=2`, `--headed`). Unknown flags are an error, so a typo never runs
-- the whole suite silently.

local args = {}

export type Parsed = {
	command: string,
	positional: { string },
	flags: { [string]: string | boolean },
}

-- Flags that take a value; every other known flag is a switch.
local VALUED = {
	config = true,
	grep = true,
	json = true,
	junit = true,
	studio = true,
	timeout = true,
	workers = true,
}

local SWITCHES = {
	help = true,
	keep = true,
	version = true,
}

function args.parse(list: { string }): Parsed
	local parsed: Parsed = { command = "", positional = {}, flags = {} }
	local index = 1
	while index <= #list do
		local item = list[index]
		if item == "--" then
			-- The separator `lune run` passes through; nothing to parse.
			index += 1
			continue
		end
		local name, inline = string.match(item, "^%-%-([%w%-]+)=(.*)$")
		if not name then
			name = string.match(item, "^%-%-([%w%-]+)$")
		end
		if item == "-h" then
			name = "help"
		elseif item == "-v" then
			name = "version"
		end
		if name then
			if VALUED[name] then
				local value = inline
				if value == nil then
					index += 1
					value = list[index]
				end
				if value == nil or value == "" then
					error(`--{name} needs a value`, 0)
				end
				parsed.flags[name] = value
			elseif SWITCHES[name] then
				if inline ~= nil then
					error(`--{name} does not take a value`, 0)
				end
				parsed.flags[name] = true
			else
				error(`unknown option --{name} (see playthrough help)`, 0)
			end
		elseif parsed.command == "" then
			parsed.command = item
		else
			table.insert(parsed.positional, item)
		end
		index += 1
	end
	return parsed
end

-- A whole number flag within bounds, or the default.
function args.integer(parsed: Parsed, name: string, default: number, min: number, max: number): number
	local raw = parsed.flags[name]
	if raw == nil then
		return default
	end
	local value = tonumber(raw)
	if value == nil or value % 1 ~= 0 or value < min or value > max then
		error(`--{name} must be a whole number from {min} to {max}`, 0)
	end
	return value
end

function args.text(parsed: Parsed, name: string): string?
	local value = parsed.flags[name]
	return if type(value) == "string" then value else nil
end

return args
