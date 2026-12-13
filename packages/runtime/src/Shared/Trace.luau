--!strict
-- Traces: each command a test sends a client, written the way the test wrote it
-- (`getByRole("button", { name = "Buy" }).click()`), for the timeline of a failed test.
-- Pure: Lune tests it.

local Locator = require("./Locator")
local Values = require("./Assertions/Values")

local Trace = {}

Trace.MAX_ENTRIES = 300 -- per test; later commands are counted, not kept
Trace.MAX_SCREEN = 6000 -- characters of each screen kept

-- Commands whose screen after is worth keeping: the rest only read or leave.
Trace.WITHOUT_SCREEN = {
	snapshot = true,
	query = true,
	remoteEvents = true,
	coverage = true,
	leave = true,
}

local function format(value: any): string
	if typeof(value) == "Instance" then
		return (value :: any):GetFullName()
	end
	return Values.format(value)
end

-- The arguments as a call's list: positional values, then the options table when it has any.
local function call(name: string, values: { any }, options: { [string]: any }?): string
	local parts = {}
	for _, value in values do
		table.insert(parts, format(value))
	end
	if options and next(options) ~= nil then
		table.insert(parts, format(options))
	end
	return `{name}({table.concat(parts, ", ")})`
end

local function unpacked(packed: any): { any }
	local list = {}
	if type(packed) == "table" then
		for index = 1, packed.n or #packed do
			list[index] = packed[index]
		end
	end
	return list
end

function Trace.describe(name: string, args: { [string]: any }): string
	if name == "action" then
		return `{Locator.describe(args.steps)}.{call(args.action, {}, args.params)}`
	elseif name == "assert" then
		local matcher = call(args.matcher, args.args or {})
		return `expect({Locator.describe(args.steps)}){if args.negate then ".never" else ""}.{matcher}`
	elseif name == "waitFor" then
		return `{Locator.describe(args.steps)}.{call("waitFor", {}, { state = args.state })}`
	elseif name == "query" then
		return `{Locator.describe(args.steps)}.{call(args.query, {}, args.params)}`
	elseif name == "press" or name == "keyDown" or name == "keyUp" then
		return call(name, { args.key })
	elseif name == "hold" then
		return call(name, { args.key, args.seconds })
	elseif name == "type" then
		return call(name, { args.text })
	elseif name == "mouseMove" then
		return call(name, { args.point })
	elseif name == "mouseClick" then
		return call(name, { args.point }, { button = args.button, count = args.count })
	elseif name == "wheel" then
		return call(name, { args.point, args.delta })
	elseif name == "moveTo" then
		return call(name, { args.target })
	elseif name == "triggerPrompt" then
		return call(name, { args.prompt })
	elseif name == "clickPart" then
		return call(name, { args.part }, { button = args.button })
	elseif name == "call" then
		return call(`call {string.format("%q", args.name)}`, unpacked(args.params))
	elseif name == "fireServer" or name == "invokeServer" then
		local list = unpacked(args.args)
		table.insert(list, 1, args.remote)
		return call(name, list)
	end
	return `{name}()`
end

-- A screen cut to MAX_SCREEN characters, saying so when it was cut.
function Trace.screen(text: string?): string?
	if text == nil or #text <= Trace.MAX_SCREEN then
		return text
	end
	return string.sub(text, 1, Trace.MAX_SCREEN) .. `\n… {#text - Trace.MAX_SCREEN} more characters`
end

return Trace
