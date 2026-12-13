--!strict
-- playthrough survey --write: specs written from a survey (survey.luau), plain enough to edit,
-- each in a feature folder under the level's specs folder's generated/:
--
--   integration  generated/smoke/Smoke.integration.luau          modules require; the server logs no error
--                generated/datastores/DataStores.integration.luau a save round trip per store found
--   e2e          generated/remotes/Remotes.e2e.luau              each remote survives bad arguments
--                generated/join/Join.e2e.luau                    a clean join, within perf budgets
--                generated/interface/Interface.e2e.luau          buttons accessible and clickable, layout fits
--                generated/world/Prompts.e2e.luau                each ProximityPrompt triggers after a walk
--                generated/world/ClickDetectors.e2e.luau         each ClickDetector's part takes a click
--                generated/world/Tools.e2e.luau                  each Tool can be equipped
--
-- The remotes check is end-to-end, not integration: Roblox runs a remote's server handler only
-- for a message from a player, and the integration level has none.
--
-- Each file starts with a marker holding the hash of what was written. Writing again replaces a
-- file only while that hash still matches its text: a file someone edited (or wrote) is left alone
-- and reported, so regenerating never loses work.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local config = require("../config/config")
local paths = require("../util/paths")
local survey = require("./survey")

local specs = {}

specs.MARKER = "-- playthrough-generated sha256:"

export type File = { file: string, source: string }
export type Written = { file: string, status: "created" | "updated" | "unchanged" | "skipped", reason: string? }

-- Modules the server can require: those in client-only containers run on a player's machine.
local SERVER_SIDE = {
	ReplicatedStorage = true,
	ReplicatedFirst = true,
	ServerScriptService = true,
	ServerStorage = true,
	Workspace = true,
}

local function quote(text: string): string
	return string.format("%q", text)
end

local function list(path: { string }): string
	local parts = {}
	for _, name in path do
		table.insert(parts, quote(name))
	end
	return `\{ {table.concat(parts, ", ")} }`
end

-- A level's folder for generated specs: its `specs` when that is a folder, else the default.
function specs.folder(specsSetting: string, default: string): string
	if string.find(specsSetting, "[%*%?%[]") then
		return default
	end
	return paths.normalize(specsSetting)
end

-- The require of the runtime from `file`, the way the demo's specs write it: a path relative to
-- the spec file (the test place mounts both where they are on disk). One place to change it.
function specs.requireRuntime(file: string, runtime: string): string
	local directory = string.match(paths.normalize(file), "^(.*)/[^/]*$") or "."
	local relative = paths.relative(directory, runtime)
	if string.sub(relative, 1, 1) ~= "." then
		relative = "./" .. relative
	end
	return `local Playthrough = require({quote(relative)})`
end

local function header(title: string, pass: string): string
	return table.concat({
		"--!strict",
		`-- {title}`,
		`-- Pass: {pass}`,
		"--",
		"-- Written by `playthrough survey --write` from what the game had when it was surveyed. Edit it",
		"-- as you like: once edited, `survey --write` leaves it alone. To have it written again, delete",
		"-- it and run `playthrough survey --write` (add --cached to reuse the last survey).",
	}, "\n")
end

local FIND = [[
-- The instance at `path`, names from the DataModel down, waiting for each as the game may still
-- be building it.
local function find(path: { string }): Instance
	local node: Instance? = game
	for _, name in path do
		node = (node :: Instance):WaitForChild(name, 10)
		assert(node, `{table.concat(path, ".")} is not in the game`)
	end
	return node :: Instance
end
]]

local function smoke(found: survey.Survey, file: string, runtime: string): string
	local modules = {}
	for _, path in found.modules do
		if SERVER_SIDE[path[1]] then
			table.insert(modules, `\t{list(path)},`)
		end
	end
	return table.concat({
		header(
			"Smoke: the game's server starts cleanly.",
			"every ModuleScript the server can reach requires without an error, and the server's\n-- output since it started holds no error from the game (Roblox's own are left out). Integration\n-- files share a server, so an error another spec file caused also shows here."
		),
		"",
		'local LogService = game:GetService("LogService")',
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		FIND,
		"-- Client-only modules (StarterPlayer, StarterGui) are left out: they expect a player.",
		if #modules > 0
			then `local MODULES: \{ \{ string } } = \{\n{table.concat(modules, "\n")}\n}`
			else "local MODULES: { { string } } = {} -- the survey found none",
		"",
		"return Playthrough.spec(function()",
		"\tfor _, path in MODULES do",
		'\t\ttest(`{table.concat(path, ".")} requires without an error`, function()',
		"\t\t\t(require :: any)(find(path)) -- a path only known as the test runs",
		"\t\tend)",
		"\tend",
		"",
		'\ttest("the server\'s output has no errors from the game", function()',
		"\t\tlocal errors = {}",
		"\t\tfor _, entry in LogService:GetLogHistory() do",
		'\t\t\tif entry.messageType == Enum.MessageType.MessageError and string.sub(entry.message, 1, 8) ~= "[Roblox]" then',
		"\t\t\t\ttable.insert(errors, entry.message)",
		"\t\t\tend",
		"\t\tend",
		"\t\texpect(errors).toEqual({})",
		"\tend)",
		"end)",
		"",
	}, "\n")
end

local function dataStores(found: survey.Survey, file: string, runtime: string): string
	local stores = {}
	for _, store in found.dataStores do
		table.insert(stores, `\t\{ name = {quote(store.name)}, ordered = {store.ordered} },`)
	end
	return table.concat({
		header(
			"DataStores: a save round trip in each store the game's scripts name.",
			"a value written is read back the same, then updated, then removed. The stores are\n-- Playthrough's in-memory ones, the game's own in a test build (ReplicatedStorage.Playthrough.DataStores),\n-- seeded empty here. To test your save code rather than the store, call your game's save and\n-- load functions in place of SetAsync and GetAsync, with the data your game saves."
		),
		"",
		'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		"local STORES = {",
		table.concat(stores, "\n"),
		"}",
		"",
		'local KEY = "Playthrough_RoundTrip"',
		"",
		"-- Required inside each test: the in-memory DataStores exist only in a test build, and the spec",
		"-- body also runs when the tests are listed.",
		"local function dataStores(): any",
		'\treturn require(ReplicatedStorage:WaitForChild("Playthrough"):WaitForChild("DataStores")) :: any',
		"end",
		"",
		"return Playthrough.spec(function()",
		"\tfor _, entry in STORES do",
		"\t\tif entry.ordered then",
		"\t\t\ttest(`{entry.name} (ordered) saves a number and reads it back`, function()",
		"\t\t\t\tlocal store = dataStores():GetOrderedDataStore(entry.name)",
		"\t\t\t\tstore:SetAsync(KEY, 10)",
		"\t\t\t\texpect(store:GetAsync(KEY)).toBe(10)",
		"\t\t\t\tstore:IncrementAsync(KEY, 1)",
		"\t\t\t\texpect(store:GetAsync(KEY)).toBe(11)",
		"\t\t\t\tstore:RemoveAsync(KEY)",
		"\t\t\t\texpect((store:GetAsync(KEY))).toBeNil()",
		"\t\t\tend)",
		"\t\telse",
		"\t\t\ttest(`{entry.name} saves and reads back`, function()",
		"\t\t\t\tlocal store = dataStores():GetDataStore(entry.name)",
		'\t\t\t\tlocal save = { coins = 10, items = { "sword" } }',
		"\t\t\t\tstore:SetAsync(KEY, save)",
		"\t\t\t\texpect(store:GetAsync(KEY)).toEqual(save)",
		"\t\t\t\tstore:UpdateAsync(KEY, function(old: any)",
		"\t\t\t\t\told.coins += 1",
		"\t\t\t\t\treturn old",
		"\t\t\t\tend)",
		"\t\t\t\texpect(store:GetAsync(KEY).coins).toBe(11)",
		"\t\t\t\tstore:RemoveAsync(KEY)",
		"\t\t\t\texpect((store:GetAsync(KEY))).toBeNil()",
		"\t\t\tend)",
		"\t\tend",
		"\tend",
		"end)",
		"",
	}, "\n")
end

local function remotes(found: survey.Survey, file: string, runtime: string): string
	local entries = {}
	for _, remote in found.remotes do
		-- A Remo remote by its dotted name; any other by its full path, which no two remotes share.
		local name = remote.remo or survey.dotted(remote.path)
		table.insert(entries, `\t\{ name = {quote(name)}, class = {quote(remote.class)} },`)
	end
	return table.concat({
		header(
			"Remotes: each remote stands up to a modified client, as an exploiter would send.",
			"while one player sends every remote nil, wrong types, huge numbers, NaN, long strings and\n-- deep tables, the game logs no error (failOnErrors), each RemoteFunction answers instead of\n-- throwing, and the server receives every event. A failure names the remote and the error your\n-- handler raised: check the arguments' types and ranges before using them.\n-- End-to-end, not integration: Roblox runs a remote's server handler only for a message from a\n-- player, and an integration session has none."
		),
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		"local REMOTES = {",
		table.concat(entries, "\n"),
		"}",
		"",
		"local function nested(depth: number): { any }",
		"\tlocal value = {}",
		"\tfor _ = 1, depth do",
		"\t\tvalue = { value }",
		"\tend",
		"\treturn value",
		"end",
		"",
		"-- What a modified client can send; each is a list of arguments.",
		"local BAD_ARGUMENTS: { { name: string, args: { any } } } = {",
		'\t{ name = "no arguments", args = table.pack() },',
		'\t{ name = "nil", args = table.pack(nil, nil) },',
		'\t{ name = "a boolean", args = table.pack(true) },',
		'\t{ name = "negative numbers", args = table.pack(-1, -1e9) },',
		'\t{ name = "huge numbers", args = table.pack(1e308, 2 ^ 53) },',
		'\t{ name = "infinity", args = table.pack(math.huge, -math.huge) },',
		'\t{ name = "NaN", args = table.pack(0 / 0) },',
		'\t{ name = "a fraction", args = table.pack(0.5) },',
		'\t{ name = "an empty string", args = table.pack("") },',
		'\t{ name = "a long string", args = table.pack(string.rep("x", 10000)) },',
		'\t{ name = "an empty table", args = table.pack({}) },',
		'\t{ name = "a table of wrong values", args = table.pack({ id = -1, amount = 0 / 0, name = {} }) },',
		'\t{ name = "a deep table", args = table.pack(nested(30)) },',
		'\t{ name = "an Instance", args = table.pack(workspace) },',
		'\t{ name = "wrong types in every place", args = table.pack("x", {}, true, -1, "y") },',
		"}",
		"",
		"return Playthrough.spec({ clients = 1, failOnErrors = true }, function()",
		"\tfor _, remote in REMOTES do",
		"\t\ttest(`{remote.name} survives bad arguments`, function(session)",
		"\t\t\tlocal player = session:client(1)",
		"\t\t\tfor _, case in BAD_ARGUMENTS do",
		"\t\t\t\tlocal args = case.args :: any",
		'\t\t\t\tif remote.class == "RemoteFunction" then',
		"\t\t\t\t\tlocal ok, problem = pcall(player.invokeServer, player, remote.name, table.unpack(args, 1, args.n))",
		"\t\t\t\t\tif not ok then",
		'\t\t\t\t\t\tlocal message = if type(problem) == "table" then problem.message else tostring(problem)',
		"\t\t\t\t\t\terror(`{remote.name} threw when sent {case.name}: {message}`, 0)",
		"\t\t\t\t\tend",
		"\t\t\t\telse",
		"\t\t\t\t\tplayer:fireServer(remote.name, table.unpack(args, 1, args.n))",
		"\t\t\t\tend",
		"\t\t\tend",
		'\t\t\tif remote.class ~= "RemoteFunction" then',
		"\t\t\t\tsession:waitFor(function()",
		"\t\t\t\t\treturn #session:remoteEvents(remote.name) >= #BAD_ARGUMENTS",
		"\t\t\t\tend, { message = `the server to receive all {#BAD_ARGUMENTS} events of {remote.name}` })",
		"\t\t\tend",
		"\t\t\t-- A handler that yields (a save) can still fail after the last event arrived.",
		"\t\t\ttask.wait(1)",
		"\t\t\texpect(player.player.Parent).toBeTruthy() -- the server did not kick the player",
		"\t\tend)",
		"\tend",
		"end)",
		"",
	}, "\n")
end

-- The ScreenGuis shown on join, and what of them a test waits for.
local function shownGuis(found: survey.Survey): { survey.Gui }
	local out = {}
	for _, gui in found.guis do
		if gui.enabled then
			table.insert(out, gui)
		end
	end
	return out
end

local function join(found: survey.Survey, file: string, runtime: string): string
	local waits = {}
	for _, gui in shownGuis(found) do
		table.insert(waits, `\t\tplayer:getByName({quote(gui.name)}):waitFor(\{ state = "attached" })`)
	end
	return table.concat({
		header(
			"Join: a player joins cleanly.",
			"the character spawns, the ScreenGuis the survey saw on join appear, the client's output\n-- since it started holds no error from the game, and the first seconds in the game stay within\n-- the perf budgets below. They are generous; tighten them to your target (frameTime = 33 for 30 fps)."
		),
		"",
		'local LogService = game:GetService("LogService")',
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		"-- Runs on the player's client: the errors in its output, Roblox's own left out.",
		'local clientErrors = Playthrough.clientFunction("clientErrors", function()',
		"\tlocal errors = {}",
		"\tfor _, entry in LogService:GetLogHistory() do",
		'\t\tif entry.messageType == Enum.MessageType.MessageError and string.sub(entry.message, 1, 8) ~= "[Roblox]" then',
		"\t\t\ttable.insert(errors, entry.message)",
		"\t\tend",
		"\tend",
		"\treturn errors",
		"end)",
		"",
		"return Playthrough.spec({",
		"\tclients = 1,",
		"\tfailOnErrors = true,",
		"\tbudgets = { frameTime = 250, memory = 300, dataSent = 200 }, -- ms (95th percentile), MB, KB/s",
		"}, function()",
		'\ttest("a player joins with no errors", function(session)',
		"\t\tlocal player = session:client(1)",
		"\t\tsession:waitFor(function()",
		"\t\t\treturn player.player.Character",
		'\t\tend, { message = "the character to spawn" })',
		table.concat(waits, "\n"),
		"\t\texpect(player:call(clientErrors)).toEqual({})",
		"\tend)",
		"",
		'\ttest("the first seconds in the game stay within the perf budgets", function()',
		"\t\t-- The budgets measure every frame of the test on the client.",
		"\t\ttask.wait(5)",
		"\tend)",
		"end)",
		"",
	}, "\n")
end

-- How a test finds an element: its test id, else its text when no other shown element of its
-- kind has it, else its name when unique, else its name and position among the same names. A
-- text box's survey text is its placeholder, which locators do not match: by test id or name.
function specs.locator(element: survey.Element, all: { survey.Element }, role: string): string
	if element.testId then
		return `getByTestId({quote(element.testId)})`
	end
	local sameText, sameName, position = 0, 0, 0
	for _, other in all do
		if other.text and other.text == element.text then
			sameText += 1
		end
		if other.name == element.name then
			sameName += 1
			if other == element then
				position = sameName
			end
		end
	end
	if element.text and sameText == 1 and role ~= "textbox" then
		return `getByRole({quote(role)}, \{ name = {quote(element.text)}, exact = true })`
	end
	if sameName == 1 then
		return `getByName({quote(element.name)})`
	end
	return `getByName({quote(element.name)}):nth({position})`
end

local function interface(found: survey.Survey, file: string, runtime: string): string
	local buttons, inputs = {}, {}
	for _, gui in shownGuis(found) do
		for _, button in gui.buttons do
			if button.visible then
				table.insert(buttons, button)
			end
		end
		for _, input in gui.inputs do
			if input.visible then
				table.insert(inputs, input)
			end
		end
	end
	local tests = {}
	for _, button in buttons do
		local name = `the {button.text or button.name} button ({button.path})`
		table.insert(
			tests,
			table.concat({
				`\ttest({quote(name .. " is accessible and takes a click")}, function(session)`,
				`\t\tlocal button = session:client(1):{specs.locator(button, buttons, "button")}`,
				"\t\texpect.soft(button).toBeAccessible()",
				"\t\tbutton:click()",
				"\tend)",
			}, "\n")
		)
	end
	for _, input in inputs do
		local name = `the {input.text or input.name} text box ({input.path})`
		table.insert(
			tests,
			table.concat({
				`\ttest({quote(name .. " takes typing")}, function(session)`,
				`\t\tlocal box = session:client(1):{specs.locator(input, inputs, "textbox")}`,
				'\t\tbox:fill("Playthrough")',
				'\t\texpect(box).toHaveText("Playthrough")',
				"\tend)",
			}, "\n")
		)
	end
	return table.concat({
		header(
			"Interface: what a player sees on join works.",
			'every text shown fits its box and every button is inside the screen; each button shown\n-- on join passes toBeAccessible (contrast 4.5:1, text of 12 px or more and not cut off, a touch\n-- target of 44x44 px; checked softly, so its click is tried too) and takes a click; each text box\n-- takes typing. Tests share one session and click in order: a button that opens a window over\n-- the next one makes that test fail "covered by"; then close the window in the test that opened it.'
		),
		"",
		'local Players = game:GetService("Players")',
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		"-- Runs on the player's client: shown text that does not fit, and shown buttons outside the screen",
		"-- (a button in a ScrollingFrame scrolls into view, so it is left out).",
		'local layoutProblems = Playthrough.clientFunction("layoutProblems", function()',
		"\tlocal problems = {}",
		"\tlocal function shown(object: Instance): (boolean, boolean)",
		"\t\tlocal scrolled = false",
		"\t\tlocal node: Instance? = object",
		'\t\twhile node and node:IsA("GuiObject") do',
		"\t\t\tif not node.Visible then",
		"\t\t\t\treturn false, scrolled",
		"\t\t\tend",
		'\t\t\tscrolled = scrolled or (node ~= object and node:IsA("ScrollingFrame"))',
		"\t\t\tnode = node.Parent",
		"\t\tend",
		"\t\treturn true, scrolled",
		"\tend",
		'\tfor _, gui in (Players.LocalPlayer :: Player):WaitForChild("PlayerGui"):GetChildren() do',
		'\t\tif not gui:IsA("ScreenGui") or not gui.Enabled then',
		"\t\t\tcontinue",
		"\t\tend",
		"\t\tlocal low, high = gui.AbsolutePosition, gui.AbsolutePosition + gui.AbsoluteSize",
		"\t\tfor _, object in gui:GetDescendants() do",
		"\t\t\tlocal visible, scrolled = shown(object)",
		'\t\t\tif not visible or not object:IsA("GuiObject") or object.AbsoluteSize.X <= 0 then',
		"\t\t\t\tcontinue",
		"\t\t\tend",
		'\t\t\tif (object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox")) and object.Text ~= "" and not object.TextFits then',
		"\t\t\t\ttable.insert(problems, `{object:GetFullName()}: its text does not fit`)",
		"\t\t\tend",
		"\t\t\tlocal from, to = object.AbsolutePosition, object.AbsolutePosition + object.AbsoluteSize",
		'\t\t\tif object:IsA("GuiButton") and not scrolled and (from.X < low.X or from.Y < low.Y or to.X > high.X or to.Y > high.Y) then',
		"\t\t\t\ttable.insert(problems, `{object:GetFullName()}: outside the screen`)",
		"\t\t\tend",
		"\t\tend",
		"\tend",
		"\treturn problems",
		"end)",
		"",
		"return Playthrough.spec({ clients = 1 }, function()",
		'\ttest("every shown text fits and every shown button is on screen", function(session)',
		"\t\texpect(session:client(1):call(layoutProblems)).toEqual({})",
		"\tend)",
		"",
		table.concat(tests, "\n\n"),
		"end)",
		"",
	}, "\n")
end

local function prompts(found: survey.Survey, file: string, runtime: string): string
	local tests = {}
	for _, prompt in found.prompts do
		local label = string.gsub(`{prompt.action} {prompt.object}`, "^%s+", "")
		table.insert(
			tests,
			table.concat({
				`\ttest({quote(`{survey.dotted(prompt.path)} ({label}) triggers after walking to it`)}, function(session)`,
				"\t\tlocal player = session:client(1)",
				`\t\tlocal prompt = find({list(prompt.path)}) :: ProximityPrompt`,
				"\t\tplayer:moveTo(prompt.Parent :: Instance)",
				"\t\tplayer:triggerPrompt(prompt)",
				"\tend)",
			}, "\n")
		)
	end
	return table.concat({
		header(
			"Prompts: each ProximityPrompt can be used by walking to it.",
			"the player walks to the prompt's part and holds its key until Triggered fires. One the\n-- character cannot reach (walls, a locked area) fails with how far it got: move the character\n-- there on the server first (player.player.Character:PivotTo(...)), or unlock the area."
		),
		"",
		specs.requireRuntime(file, runtime),
		"local test = Playthrough.test",
		"",
		FIND,
		"return Playthrough.spec({ clients = 1 }, function()",
		table.concat(tests, "\n\n"),
		"end)",
		"",
	}, "\n")
end

local function clickDetectors(found: survey.Survey, file: string, runtime: string): string
	local tests = {}
	for _, detector in found.clickDetectors do
		table.insert(
			tests,
			table.concat({
				`\ttest({quote(`{survey.dotted(detector.path)} takes a click from a player`)}, function(session)`,
				`\t\tclickAndSee(session, find({list(detector.path)}) :: ClickDetector)`,
				"\tend)",
			}, "\n")
		)
	end
	return table.concat({
		header(
			"ClickDetectors: each part with a ClickDetector can be clicked by a player.",
			"the player walks to the part and clicks it where their camera shows it, and the server's\n-- MouseClick fires for that player; the game logs no error (failOnErrors). One the character\n-- cannot reach, or that the camera does not show from there (behind a wall, above the view),\n-- fails saying so: walk somewhere it shows first (player:moveTo(Vector3.new(...)))."
		),
		"",
		specs.requireRuntime(file, runtime),
		"local test = Playthrough.test",
		"",
		FIND,
		"-- The part to click: the detector's parent, or the first part of a model.",
		"local function partOf(detector: ClickDetector): BasePart",
		"\tlocal parent = detector.Parent :: Instance",
		'\tlocal part = if parent:IsA("BasePart") then parent else parent:FindFirstChildWhichIsA("BasePart", true)',
		"\tassert(part, `{detector:GetFullName()} has no part to click`)",
		"\treturn part",
		"end",
		"",
		"local function clickAndSee(session: Playthrough.Session, detector: ClickDetector)",
		"\tlocal player = session:client(1)",
		"\tlocal part = partOf(detector)",
		"\tlocal clicked = false",
		"\tlocal connection = detector.MouseClick:Connect(function(who)",
		"\t\tclicked = clicked or who == player.player",
		"\tend)",
		"\tplayer:moveTo(part)",
		"\tplayer:clickPart(part)",
		"\tlocal ok, problem = pcall(session.waitFor, session, function()",
		"\t\treturn clicked",
		"\tend, { message = `the server to see {player.player.Name} click {detector:GetFullName()}` })",
		"\tconnection:Disconnect()",
		"\tif not ok then",
		"\t\terror(problem, 0)",
		"\tend",
		"end",
		"",
		"return Playthrough.spec({ clients = 1, failOnErrors = true }, function()",
		table.concat(tests, "\n\n"),
		"end)",
		"",
	}, "\n")
end

local function tools(found: survey.Survey, file: string, runtime: string): string
	local tests = {}
	for _, path in found.tools do
		table.insert(
			tests,
			table.concat({
				`\ttest({quote(`{survey.dotted(path)} can be equipped`)}, function(session)`,
				`\t\tequipAndSee(session, {list(path)})`,
				"\tend)",
			}, "\n")
		)
	end
	return table.concat({
		header(
			"Tools: each Tool can be equipped.",
			"the player's character holds the tool, on the server and on the player's screen, and the\n-- game logs no error as it is equipped (failOnErrors). A tool in StarterPack is the copy in the\n-- player's Backpack; any other is given to the player as a copy first, as the game would give it."
		),
		"",
		specs.requireRuntime(file, runtime),
		"local test, expect = Playthrough.test, Playthrough.expect",
		"",
		FIND,
		"-- Runs on the player's client: the name of the tool their character holds, once it shows.",
		'local held = Playthrough.clientFunction("heldTool", function(): string?',
		'\tlocal character = (game:GetService("Players").LocalPlayer :: Player).Character',
		"\tfor _ = 1, 50 do",
		'\t\tlocal tool = character and character:FindFirstChildOfClass("Tool")',
		"\t\tif tool then",
		"\t\t\treturn tool.Name",
		"\t\tend",
		"\t\ttask.wait(0.1)",
		"\tend",
		"\treturn nil",
		"end)",
		"",
		"local function equipAndSee(session: Playthrough.Session, path: { string })",
		"\tlocal player = session:client(1)",
		"\tlocal character = session:waitFor(function()",
		"\t\treturn player.player.Character",
		'\tend, { message = "the character to spawn" }) :: Model',
		'\tlocal backpack = player.player:WaitForChild("Backpack")',
		"\tlocal name = path[#path]",
		'\tlocal tool: Instance? = if path[1] == "StarterPack" then backpack:WaitForChild(name, 10) else nil',
		"\tif not tool then",
		"\t\tlocal copy = find(path):Clone()",
		"\t\tcopy.Parent = backpack",
		"\t\ttool = copy",
		"\tend",
		'\tlocal humanoid = character:WaitForChild("Humanoid") :: Humanoid',
		"\thumanoid:EquipTool(tool :: Tool)",
		"\tsession:waitFor(function()",
		"\t\treturn (tool :: Tool).Parent == character",
		"\tend, { message = `{name} to be in {player.player.Name}'s hand` })",
		"\texpect(player:call(held)).toBe(name)",
		"\thumanoid:UnequipTools()",
		"end",
		"",
		"return Playthrough.spec({ clients = 1, failOnErrors = true }, function()",
		table.concat(tests, "\n\n"),
		"end)",
		"",
	}, "\n")
end

-- The specs for `found`: only those it has something for.
function specs.plan(found: survey.Survey, settings: config.Config): { File }
	local integration = paths.join(specs.folder(settings.integration.specs, "tests/integration"), "generated")
	local e2e = paths.join(specs.folder(settings.run.specs, "tests/e2e"), "generated")
	local runtime = settings.runtime
	local files: { File } = {}
	local function add(file: string, build: (survey.Survey, string, string) -> string)
		table.insert(files, { file = file, source = build(found, file, runtime) })
	end
	add(paths.join(integration, "smoke", "Smoke.integration.luau"), smoke)
	if #found.dataStores > 0 then
		add(paths.join(integration, "datastores", "DataStores.integration.luau"), dataStores)
	end
	if #found.remotes > 0 then
		add(paths.join(e2e, "remotes", "Remotes.e2e.luau"), remotes)
	end
	add(paths.join(e2e, "join", "Join.e2e.luau"), join)
	if not found.screenError and #shownGuis(found) > 0 then
		add(paths.join(e2e, "interface", "Interface.e2e.luau"), interface)
	end
	if #found.prompts > 0 then
		add(paths.join(e2e, "world", "Prompts.e2e.luau"), prompts)
	end
	if #found.clickDetectors > 0 then
		add(paths.join(e2e, "world", "ClickDetectors.e2e.luau"), clickDetectors)
	end
	if #found.tools > 0 then
		add(paths.join(e2e, "world", "Tools.e2e.luau"), tools)
	end
	return files
end

local function hash(body: string): string
	return serde.hash("sha256", (string.gsub(body, "\r\n", "\n")))
end

-- The file's text with its marker: the marker's hash covers everything after the marker line.
function specs.stamp(source: string): string
	return `{specs.MARKER}{hash(source)}\n{source}`
end

-- Whether a file on disk is still as written: its marker's hash matches the rest of it. Nil and
-- a reason when it is not ours or was edited.
function specs.untouched(text: string): (boolean, string?)
	local normal = string.gsub(text, "\r\n", "\n")
	local recorded, body = string.match(normal, "^" .. string.gsub(specs.MARKER, "%p", "%%%0") .. "(%x+)\n(.*)$")
	if not recorded then
		return false, "not written by playthrough survey (no marker on its first line)"
	end
	if hash(body :: string) ~= recorded then
		return false, "edited since it was written"
	end
	return true, nil
end

-- Writes `files` (or only says what it would, with `dryRun`), never over a file someone edited.
function specs.write(files: { File }, dryRun: boolean): { Written }
	local out: { Written } = {}
	for _, entry in files do
		local text = specs.stamp(entry.source)
		local status: "created" | "updated" | "unchanged" | "skipped" = "created"
		local reason: string? = nil
		if fs.isFile(entry.file) then
			local existing = fs.readFile(entry.file)
			local ours, why = specs.untouched(existing)
			if not ours then
				status, reason = "skipped", why
			elseif string.gsub(existing, "\r\n", "\n") == text then
				status = "unchanged"
			else
				status = "updated"
			end
		end
		if not dryRun and (status == "created" or status == "updated") then
			local directory = string.match(entry.file, "^(.*)/[^/]*$")
			if directory and not fs.isDir(directory) then
				fs.writeDir(directory)
			end
			fs.writeFile(entry.file, text)
		end
		table.insert(out, { file = entry.file, status = status, reason = reason })
	end
	return out
end

return specs
