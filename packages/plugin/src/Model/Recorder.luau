--!strict
-- The recorder's code generator: what a player did in a play session (buttons clicked, text typed,
-- prompts triggered, parts clicked, texts checked) in, a spec file's source out. No waits: every
-- action and locator assertion waits for its element itself. Pure, so Lune tests it.

local Picker = require("./Picker")

local Recorder = {}

export type Point = { x: number, y: number, z: number }

-- `locator` is Picker code without the client (`getByTestId("buy")`); `path` is a world
-- instance's names from its service (`{ "Workspace", "Kiosk", "Prompt" }`); `at` is where the
-- character stood.
export type Event = {
	kind: "click" | "fill" | "prompt" | "clickPart" | "expectText",
	locator: string?,
	text: string?,
	submit: boolean?,
	path: { string }?,
	at: Point?,
}

export type Options = { name: string? }

Recorder.DEFAULT_NAME = "a recorded playthrough"
-- The plugin setting the play client writes the recording to and the edit place reads it from.
Recorder.SETTING = "PlaythroughRecording"

-- Studs on the ground plane a character may be from where the spec last walked it before a world
-- action gets a moveTo of its own (moveTo itself counts 2 studs as arrived).
local NEAR = 4

local RESERVED: { [string]: boolean } = {}
for _, word in
	string.split(
		"and break continue do else elseif end false for function if in local nil not or repeat return then true until while type export typeof Playthrough test expect session player workspace game script require Vector3",
		" "
	)
do
	RESERVED[word] = true
end

-- Adds an event; typing into the same box again replaces what was typed before.
function Recorder.add(events: { Event }, event: Event)
	local last = events[#events]
	if last and event.kind == "fill" and last.kind == "fill" and last.locator == event.locator then
		events[#events] = event
	else
		table.insert(events, event)
	end
end

-- 24, -18.5: a tenth of a stud is close enough to walk to.
local function number(value: number): string
	local rounded = math.round(value * 10) / 10
	if rounded == math.floor(rounded) then
		return string.format("%d", rounded)
	end
	return string.format("%.1f", rounded)
end

-- A local's name from an instance's last two names: { "Workspace", "Kiosk", "Prompt" } is kioskPrompt.
local function variable(path: { string }, taken: { [string]: boolean }): string
	local name = ""
	for index = math.max(2, #path - 1), #path do
		for word in string.gmatch(path[index], "%w+") do
			local first = string.sub(word, 1, 1)
			name ..= (if name == "" then string.lower(first) else string.upper(first)) .. string.sub(word, 2)
		end
	end
	if name == "" or string.match(name, "^%d") then
		name = "instance" .. name
	end
	local base, count = name, 1
	while taken[name] or RESERVED[name] do
		count += 1
		name = `{base}{count}`
	end
	taken[name] = true
	return name
end

-- workspace:WaitForChild("Kiosk"):WaitForChild("Prompt"): it waits for streaming and replication.
local function expression(path: { string }): string
	local code = if path[1] == "Workspace" then "workspace" else `game:GetService({Picker.quote(path[1])})`
	for index = 2, #path do
		code ..= `:WaitForChild({Picker.quote(path[index])})`
	end
	return code
end

-- The spec file: one test that does what the player did, on player 1.
function Recorder.generate(events: { Event }, options: Options?): string
	local name = (options and options.name) or Recorder.DEFAULT_NAME
	local taken: { [string]: boolean } = {}
	local locals: { [string]: string } = {}
	local declarations: { string } = {}
	local body: { string } = {}
	local usesExpect = false
	local standing: Point? = nil

	local function reference(path: { string }, className: string): string
		local key = table.concat(path, "/")
		local existing = locals[key]
		if existing then
			return existing
		end
		local local_ = variable(path, taken)
		locals[key] = local_
		table.insert(declarations, `local {local_} = {expression(path)} :: {className}`)
		return local_
	end
	local function walk(at: Point?)
		if not at then
			return
		end
		local from = standing
		if from and math.sqrt((at.x - from.x) ^ 2 + (at.z - from.z) ^ 2) <= NEAR then
			return
		end
		standing = at
		table.insert(body, `player:moveTo(Vector3.new({number(at.x)}, {number(at.y)}, {number(at.z)}))`)
	end

	for _, event in events do
		local kind = event.kind
		local locator = event.locator or ""
		if kind == "click" then
			table.insert(body, `player:{locator}:click()`)
		elseif kind == "fill" then
			local submit = if event.submit then ", { submit = true }" else ""
			table.insert(body, `player:{locator}:fill({Picker.quote(event.text or "")}{submit})`)
		elseif kind == "expectText" then
			usesExpect = true
			table.insert(body, `expect(player:{locator}).toHaveText({Picker.quote(event.text or "")})`)
		elseif kind == "prompt" and event.path then
			walk(event.at)
			table.insert(body, `player:triggerPrompt({reference(event.path, "ProximityPrompt")})`)
		elseif kind == "clickPart" and event.path then
			walk(event.at)
			table.insert(body, `player:clickPart({reference(event.path, "BasePart")})`)
		end
	end
	if #body == 0 then
		body = { "-- Nothing recorded yet." }
	end

	local lines = {
		"--!strict",
		"-- Recorded with the Playthrough plugin.",
		"",
		'local Playthrough = require("../DevPackages/Playthrough")',
		if usesExpect
			then "local test, expect = Playthrough.test, Playthrough.expect"
			else "local test = Playthrough.test",
		"",
	}
	if #declarations > 0 then
		table.move(declarations, 1, #declarations, #lines + 1, lines)
		table.insert(lines, "")
	end
	table.insert(lines, "return Playthrough.spec({ clients = 1 }, function()")
	table.insert(lines, `\ttest({Picker.quote(name)}, function(session)`)
	table.insert(lines, "\t\tlocal player = session:client(1)")
	for _, line in body do
		table.insert(lines, `\t\t{line}`)
	end
	table.insert(lines, "\tend)")
	table.insert(lines, "end)")
	table.insert(lines, "")
	return table.concat(lines, "\n")
end

return Recorder
