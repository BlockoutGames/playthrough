--!strict
-- What e2e specs can reach, from a survey: locators, remotes by the name a test uses, the code
-- that finds prompts, click detectors and tools, and whole tests that compile.
local Playthrough = require("../../../packages/runtime/src")
local luau = require("@lune/luau")
local survey = require("../../../packages/cli/src/survey/survey")
local targets = require("../../../packages/cli/src/survey/targets")
local test, expect = Playthrough.test, Playthrough.expect

local function found(): survey.Survey
	return {
		version = 1,
		at = 5,
		project = "default.project.json",
		remotes = {
			{ path = { "ReplicatedStorage", "Remotes", "Buy" }, class = "RemoteEvent" },
			{
				path = { "ReplicatedStorage", "remo", "container", "shop.get" },
				class = "RemoteFunction",
				remo = "shop.get",
			},
		},
		prompts = {
			{ path = { "Workspace", "Kiosk", "Prompt" }, action = "Open", object = "Kiosk", hold = 0.5, distance = 10 },
		},
		clickDetectors = { { path = { "Workspace", "Button", "Detector" }, distance = 32 } },
		guis = {
			{
				name = "Hud",
				enabled = true,
				buttons = {
					{ name = "Shop", path = "Shop", text = "Shop", testId = "open-shop", visible = true },
					{ name = "Close", path = "Window > Close", text = "Close $5}", visible = false },
				},
				inputs = { { name = "Name", path = "Name", text = "Your name", visible = true } },
			},
		},
		dataStores = {},
		modules = {},
		tools = { { "StarterPack", "Sword" } },
		spawns = {},
		starterGuis = {},
	}
end

return Playthrough.spec(function()
	test("locators for every button and text box, hidden ones too", function()
		local built = targets.build(found())
		expect(built.at).toBe(5)
		expect(built.locators).toEqual({
			{
				code = 'getByTestId("open-shop")',
				role = "button",
				label = "Shop",
				testId = "open-shop" :: string?,
				text = "Shop",
				name = "Shop",
				gui = "Hud",
				path = "Shop",
				visible = true,
			},
			{
				code = 'getByRole("button", { name = "Close $5}", exact = true })',
				role = "button",
				testId = nil :: string?,
				label = "Close $5}",
				text = "Close $5}",
				name = "Close",
				gui = "Hud",
				path = "Window > Close",
				visible = false,
			},
			{
				code = 'getByName("Name")',
				role = "textbox",
				testId = nil :: string?,
				label = "Name",
				text = "Your name",
				name = "Name",
				gui = "Hud",
				path = "Name",
				visible = true,
			},
		})
	end)

	test("remotes by path or Remo name; prompts, click detectors and tools with the code that finds them", function()
		local built = targets.build(found())
		expect(built.remotes).toEqual({
			{ name = "ReplicatedStorage.Remotes.Buy", class = "RemoteEvent", path = "ReplicatedStorage.Remotes.Buy" },
			{ name = "shop.get", class = "RemoteFunction", path = "ReplicatedStorage.remo.container.shop.get" },
		})
		expect(built.prompts[1]).toEqual({
			path = "Workspace.Kiosk.Prompt",
			label = "Open Kiosk",
			find = 'workspace:WaitForChild("Kiosk"):WaitForChild("Prompt") :: ProximityPrompt',
			call = 'triggerPrompt(workspace:WaitForChild("Kiosk"):WaitForChild("Prompt") :: ProximityPrompt)',
		})
		expect(built.clickDetectors[1].label).toBe("Button")
		expect(built.clickDetectors[1].call).toBe('clickPart(workspace:WaitForChild("Button") :: BasePart)')
		expect(built.tools[1].find).toBe('game:GetService("StarterPack"):WaitForChild("Sword") :: Tool')
	end)

	test("whole tests: each compiles, and its snippet escapes what VS Code would read as a tab stop", function()
		local built = targets.build(found())
		local kinds = {}
		for _, each in built.tests do
			table.insert(kinds, each.kind)
			local ok, problem = pcall(luau.compile, `local test, expect, workspace, game\n{each.code}`)
			expect({ name = each.name, ok = ok, problem = if ok then nil else problem }).toEqual({
				name = each.name,
				ok = true,
			})
		end
		expect(kinds).toEqual({ "button", "button", "textbox", "remote", "remote", "prompt", "click" })
		local close = built.tests[2]
		expect(close.code).toMatch('getByRole%("button", { name = "Close %$5}", exact = true }%):click%(%)')
		expect(close.snippet).toMatch('name = "Close \\%$5\\}"')
		expect(close.snippet).toMatch('^test%("clicking Close \\%$5\\} %${1:opens what it should}"')
		expect(built.tests[4].code).toMatch('session:waitForRemoteEvent%("ReplicatedStorage.Remotes.Buy"%)')
		expect(built.tests[5].code).toMatch('player:invokeServer%("shop.get"%)')
		expect(built.tests[6].name).toBe("triggering Kiosk (Open Kiosk) works")
	end)
end)
