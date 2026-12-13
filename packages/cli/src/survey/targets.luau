--!strict
-- What an end-to-end spec can reach in the game, from a survey (survey.luau), as code to paste: a
-- locator for each button and text box, each remote by the name a test gives it, the code that
-- finds each ProximityPrompt, ClickDetector and Tool, and whole tests built from them. The VS Code
-- extension completes e2e specs from it (`playthrough survey --cached --targets --json -`); the MCP
-- tool e2e_targets hands it to agents.

local generate = require("../generate/spec")
local specs = require("./specs")
local survey = require("./survey")

local targets = {}

targets.VERSION = 1

export type Locator = {
	code: string, -- getByTestId("open-shop"), as it follows `player:`
	role: "button" | "textbox",
	label: string, -- its text, test id or name
	testId: string?,
	text: string?, -- a text box's is its placeholder
	name: string,
	gui: string,
	path: string, -- inside its ScreenGui: "Frame > Open"
	visible: boolean, -- shown on join; a hidden one shows after something opens it
}
export type Remote = { name: string, class: string, path: string }
-- `call` is the client handle's method that uses it: triggerPrompt(...), clickPart(...).
export type Found = { path: string, label: string, find: string, call: string? }
export type Test = { name: string, kind: string, code: string, snippet: string }
export type Targets = {
	version: number,
	at: number, -- when the game was surveyed
	locators: { Locator },
	remotes: { Remote },
	prompts: { Found },
	clickDetectors: { Found },
	tools: { Found },
	tests: { Test },
}

local function quote(text: string): string
	return string.format("%q", text)
end

-- The code that finds the instance at `path` on the server, waiting for each part of it.
function targets.find(path: { string }, class: string): string
	local parts = { if path[1] == "Workspace" then "workspace" else `game:GetService({quote(path[1])})` }
	for index = 2, #path do
		table.insert(parts, `:WaitForChild({quote(path[index])})`)
	end
	return `{table.concat(parts)} :: {class}`
end

-- A test named `title` and `tail`, the tail its first tab stop: "clicking Shop" "opens the shop".
local function test(list: { Test }, kind: string, title: string, tail: string, lines: { string })
	-- %q would escape the snippet's marks, so only the title goes through it.
	local name = `{string.sub(quote(title), 1, -2)} {generate.mark(1, tail)}"`
	local code, snippet = generate.finish(
		`test({name}, function(session)\n\tlocal player = session:client(1)\n\t{table.concat(lines, "\n\t")}\nend)`
	)
	table.insert(list, { name = `{title} {tail}`, kind = kind, code = code, snippet = snippet })
end

local mark = generate.mark

function targets.build(found: survey.Survey): Targets
	local result: Targets = {
		version = targets.VERSION,
		at = found.at,
		locators = {},
		remotes = {},
		prompts = {},
		clickDetectors = {},
		tools = {},
		tests = {},
	}
	local tests = result.tests

	-- Hidden elements too: a test opens the window that shows them. Uniqueness is over all of a role.
	local buttons, inputs = {}, {}
	for _, gui in found.guis do
		table.move(gui.buttons, 1, #gui.buttons, #buttons + 1, buttons)
		table.move(gui.inputs, 1, #gui.inputs, #inputs + 1, inputs)
	end
	for _, gui in found.guis do
		for _, button in gui.buttons do
			local code = specs.locator(button, buttons, "button")
			local label = button.text or button.testId or button.name
			table.insert(result.locators, {
				code = code,
				role = "button",
				label = label,
				testId = button.testId,
				text = button.text,
				name = button.name,
				gui = gui.name,
				path = button.path,
				visible = button.visible and gui.enabled,
			})
			test(tests, "button", `clicking {label}`, "opens what it should", {
				`player:{code}:click()`,
				mark(2, `expect(player:getByText({quote(label)})).toBeVisible()`),
			})
		end
		for _, input in gui.inputs do
			local code = specs.locator(input, inputs, "textbox")
			local label = input.testId or input.name
			table.insert(result.locators, {
				code = code,
				role = "textbox",
				label = label,
				testId = input.testId,
				text = input.text,
				name = input.name,
				gui = gui.name,
				path = input.path,
				visible = input.visible and gui.enabled,
			})
			test(tests, "textbox", `typing in {label}`, "is kept", {
				`local box = player:{code}`,
				`box:fill("{mark(2, "Playthrough")}")`,
				`expect(box).toHaveText("{mark(2, "Playthrough")}")`,
			})
		end
	end

	for _, remote in found.remotes do
		local name = remote.remo or survey.dotted(remote.path)
		table.insert(result.remotes, { name = name, class = remote.class, path = survey.dotted(remote.path) })
		if remote.class == "RemoteFunction" then
			test(tests, "remote", `{name} answers`, "a player", {
				`local answer = player:invokeServer({quote(name)}{mark(2, "")})`,
				`expect(answer){mark(3, ".toBeTruthy()")}`,
			})
		else
			test(tests, "remote", `{name} reaches the server`, "from a player", {
				`player:fireServer({quote(name)}{mark(2, "")})`,
				`local event = session:waitForRemoteEvent({quote(name)})`,
				`expect(event.client).toBe(1)`,
			})
		end
	end

	for _, prompt in found.prompts do
		local label = (string.gsub(`{prompt.action} {prompt.object}`, "^%s+", ""))
		local find = targets.find(prompt.path, "ProximityPrompt")
		table.insert(
			result.prompts,
			{ path = survey.dotted(prompt.path), label = label, find = find, call = `triggerPrompt({find})` }
		)
		test(tests, "prompt", `triggering {prompt.path[#prompt.path - 1] or label} ({label})`, "works", {
			`local prompt = {find}`,
			"player:moveTo(prompt.Parent :: Instance)",
			"player:triggerPrompt(prompt)",
		})
	end

	for _, detector in found.clickDetectors do
		local find = targets.find(detector.path, "ClickDetector")
		local part = detector.path[#detector.path - 1] or "part"
		local partPath = { table.unpack(detector.path, 1, #detector.path - 1) }
		table.insert(result.clickDetectors, {
			path = survey.dotted(detector.path),
			label = part,
			find = find,
			call = `clickPart({targets.find(partPath, "BasePart")})`,
		})
		test(tests, "click", `clicking {part}`, "reaches the server", {
			`local detector = {find}`,
			"local clicks = 0",
			"local connection = detector.MouseClick:Connect(function(who)",
			"\tclicks += if who == player.player then 1 else 0",
			"end)",
			"player:moveTo(detector.Parent :: Instance)",
			"player:clickPart(detector.Parent :: BasePart)",
			'session:waitFor(function()\n\t\treturn clicks > 0\n\tend, { message = "the server to see the click" })',
			"connection:Disconnect()",
		})
	end

	for _, path in found.tools do
		local name = path[#path]
		table.insert(result.tools, { path = survey.dotted(path), label = name, find = targets.find(path, "Tool") })
	end
	return result
end

return targets
