--!strict
-- Snapshots: expect(value).toMatchSnapshot() keeps a value's text beside the spec and compares
-- it on every later run. The runtime never touches files (it runs in Roblox too): the command
-- line reads the spec's snapshot file and hands its table to the runner, the matcher compares
-- against it and records what the file should hold, and the command line writes that back.
-- Keys are the test's full name and a count within the test, "shop › lists the items 1", as
-- Jest's are. Pure.

local Snapshots = {}

export type Options = {
	saved: { [string]: string }?, -- the spec's snapshot file: key -> serialized value
	update: boolean?, -- --update-snapshots: a changed value is rewritten instead of failing
	ci: boolean?, -- a missing snapshot fails instead of being written, as Jest's --ci
}

type State = { options: Options, checked: { [string]: string }, test: string, count: number }

local state: State? = nil

local function identifier(key: any): boolean
	return type(key) == "string" and string.match(key, "^[%a_][%w_]*$") ~= nil
end

-- Numbers first, by value; then strings; then anything else by its text.
local function before(a: any, b: any): boolean
	local kindA, kindB = type(a), type(b)
	if kindA ~= kindB then
		if kindA == "number" or kindB == "number" then
			return kindA == "number"
		end
		return kindA < kindB
	end
	if kindA == "number" or kindA == "string" then
		return a < b
	end
	return tostring(a) < tostring(b)
end

local function scalar(value: any): string
	local kind = typeof(value)
	if kind == "string" then
		return string.format("%q", value)
	elseif kind == "nil" or kind == "boolean" or kind == "number" then
		return tostring(value)
	elseif kind == "function" or kind == "thread" then
		return `<{kind}>` -- their text is an address, different every run
	end
	return `{kind}({tostring(value)})`
end

local function serialize(value: any, indent: string, path: { [any]: boolean }): string
	if type(value) ~= "table" then
		return scalar(value)
	elseif path[value] then
		return "<cycle>"
	elseif next(value) == nil then
		return "{}"
	end
	path[value] = true
	local keys = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys, before)
	local array = true
	for index = 1, #keys do
		array = array and value[index] ~= nil
	end
	local inner = indent .. "\t"
	local lines = { "{" }
	for _, key in keys do
		local text = serialize(value[key], inner, path)
		local name = if identifier(key) then key else `[{scalar(key)}]`
		table.insert(lines, if array then `{inner}{text},` else `{inner}{name} = {text},`)
	end
	path[value] = nil
	table.insert(lines, indent .. "}")
	return table.concat(lines, "\n")
end

-- A value as text that reads well and is the same every run: keys sorted, strings quoted,
-- tables indented with tabs, a table inside itself marked <cycle>, engine values with their type.
function Snapshots.serialize(value: any): string
	return serialize(value, "", {})
end

-- The lines of two texts, those only in `saved` marked "- ", those only in `received` "+ ".
function Snapshots.diff(saved: string, received: string): string
	local old, new = string.split(saved, "\n"), string.split(received, "\n")
	-- common[i][j]: the longest run of lines old[i..] and new[j..] share, in order.
	local common: { { number } } = {}
	for i = #old + 1, 1, -1 do
		common[i] = {}
		for j = #new + 1, 1, -1 do
			if i > #old or j > #new then
				common[i][j] = 0
			elseif old[i] == new[j] then
				common[i][j] = common[i + 1][j + 1] + 1
			else
				common[i][j] = math.max(common[i + 1][j], common[i][j + 1])
			end
		end
	end
	local out = {}
	local i, j = 1, 1
	while i <= #old or j <= #new do
		if i <= #old and j <= #new and old[i] == new[j] then
			table.insert(out, "  " .. old[i])
			i += 1
			j += 1
		elseif i <= #old and (j > #new or common[i + 1][j] >= common[i][j + 1]) then
			table.insert(out, "- " .. old[i])
			i += 1
		else
			table.insert(out, "+ " .. new[j])
			j += 1
		end
	end
	return table.concat(out, "\n")
end

-- Starts a spec file's run with its saved snapshots (nil: no snapshots in this run). Returns
-- the state it replaces, for `finish` to put back: a runner can run inside a test.
function Snapshots.begin(options: Options?): any
	local outer = state
	state = if options then { options = options, checked = {}, test = "", count = 0 } else nil
	return outer
end

function Snapshots.startTest(name: string)
	if state then
		state.test = name
		state.count = 0
	end
end

-- What the snapshot file should hold for every snapshot the run checked: new and updated values,
-- and the saved one where a value did not match.
function Snapshots.finish(outer: any): { [string]: string }?
	local checked = if state then state.checked else nil
	state = outer
	return checked
end

local function keyOf(current: State, hint: string?, count: number): string
	return if hint then `{current.test}: {hint} {count}` else `{current.test} {count}`
end

-- The saved text the next match with `hint` compares against, without counting it: nil when
-- there is none yet or the run rewrites snapshots. toMatchScreenSnapshot waits for the screen to
-- show it.
function Snapshots.peek(hint: string?): string?
	if not state or state.options.update then
		return nil
	end
	return (state.options.saved or {})[keyOf(state, hint, state.count + 1)]
end

-- Compares a value with its snapshot, as a matcher: (pass, the message when it fails). `raw`
-- keeps a string as it is (a screen outline) instead of quoting it.
function Snapshots.match(value: any, hint: string?, raw: boolean?): (boolean, string)
	if not state then
		return false, "a snapshot needs the spec's snapshot file: run the spec with playthrough test or run"
	end
	state.count += 1
	local key = keyOf(state, hint, state.count)
	local received = if raw then tostring(value) else Snapshots.serialize(value)
	local saved = (state.options.saved or {})[key]
	if saved == nil and state.options.ci and not state.options.update then
		return false,
			`no snapshot {string.format("%q", key)}, and CI does not write them: run the spec locally and commit its snapshot file`
	elseif saved == nil or saved == received or state.options.update then
		state.checked[key] = received
		return true, ""
	end
	state.checked[key] = saved
	local difference = Snapshots.diff(saved, received)
	return false,
		`snapshot {string.format("%q", key)} does not match (- snapshot, + received):\n{difference}\nRun with --update-snapshots to accept the new value.`
end

return Snapshots
