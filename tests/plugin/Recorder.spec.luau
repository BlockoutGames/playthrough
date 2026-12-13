--!strict
local Playthrough = require("../../packages/runtime/src")
local Recorder = require("../../packages/plugin/src/Model/Recorder")
local luau = require("@lune/luau")
local test, expect = Playthrough.test, Playthrough.expect

type Event = Recorder.Event

local function generate(events: { Event }, name: string?): string
	local list = {}
	for _, event in events do
		Recorder.add(list, event)
	end
	local source = Recorder.generate(list, { name = name })
	luau.compile(source) -- throws on a syntax error
	return source
end

return Playthrough.spec(function()
	test("an empty recording is a whole spec file that compiles", function()
		expect(generate({})).toBe(table.concat({
			"--!strict",
			"-- Recorded with the Playthrough plugin.",
			"",
			'local Playthrough = require("../DevPackages/Playthrough")',
			"local test = Playthrough.test",
			"",
			"return Playthrough.spec({ clients = 1 }, function()",
			'\ttest("a recorded playthrough", function(session)',
			"\t\tlocal player = session:client(1)",
			"\t\t-- Nothing recorded yet.",
			"\tend)",
			"end)",
			"",
		}, "\n"))
	end)

	test("clicks, typing and a text check become actions and an assertion", function()
		local source = generate({
			{ kind = "click", locator = 'getByRole("button", { name = "Shop" })' },
			{ kind = "fill", locator = 'getByRole("textbox")', text = "Ad", submit = false },
			{ kind = "fill", locator = 'getByRole("textbox")', text = 'Ada "the" first', submit = true },
			{ kind = "expectText", locator = 'getByTestId("coins")', text = "Coins: 2" },
		}, "a player buys a sword")
		expect(source).toContain("local test, expect = Playthrough.test, Playthrough.expect\n")
		expect(source).toContain('\ttest("a player buys a sword", function(session)\n')
		expect(source).toContain(table.concat({
			'\t\tplayer:getByRole("button", { name = "Shop" }):click()',
			'\t\tplayer:getByRole("textbox"):fill("Ada \\"the\\" first", { submit = true })',
			'\t\texpect(player:getByTestId("coins")).toHaveText("Coins: 2")',
			"\tend)",
		}, "\n"))
		-- Typing into the same box again keeps only the last text.
		expect(select(2, string.gsub(source, ":fill%(", ""))).toBe(1)
		expect(source).never.toContain("task.wait")
	end)

	test("fills of different boxes are all kept", function()
		local source = generate({
			{ kind = "fill", locator = 'getByName("First")', text = "Ada" },
			{ kind = "fill", locator = 'getByName("Last")', text = "Lovelace" },
		})
		expect(source).toContain('player:getByName("First"):fill("Ada")\n')
		expect(source).toContain('player:getByName("Last"):fill("Lovelace")\n')
	end)

	test("prompts and parts walk where the player stood, once per place", function()
		local source = generate({
			{ kind = "prompt", path = { "Workspace", "Kiosk", "Prompt" }, at = { x = 24.04, y = 3, z = -18.55 } },
			{ kind = "prompt", path = { "Workspace", "Kiosk", "Prompt" }, at = { x = 25, y = 3, z = -19 } },
			{ kind = "clickPart", path = { "Workspace", "Button" }, at = { x = 0, y = 3, z = 0 } },
			{ kind = "clickPart", path = { "Workspace", "Shop", "Button" } },
		})
		expect(source).toContain(table.concat({
			'local kioskPrompt = workspace:WaitForChild("Kiosk"):WaitForChild("Prompt") :: ProximityPrompt',
			'local button = workspace:WaitForChild("Button") :: BasePart',
			'local shopButton = workspace:WaitForChild("Shop"):WaitForChild("Button") :: BasePart',
			"",
			"return",
		}, "\n"))
		expect(source).toContain(table.concat({
			"\t\tplayer:moveTo(Vector3.new(24, 3, -18.6))",
			"\t\tplayer:triggerPrompt(kioskPrompt)",
			"\t\tplayer:triggerPrompt(kioskPrompt)",
			"\t\tplayer:moveTo(Vector3.new(0, 3, 0))",
			"\t\tplayer:clickPart(button)",
			"\t\tplayer:clickPart(shopButton)",
			"\tend)",
		}, "\n"))
	end)

	test("world instances outside Workspace and odd names get safe locals", function()
		local source = generate({
			{ kind = "clickPart", path = { "ReplicatedStorage", "1 Model", "end" } },
			{ kind = "clickPart", path = { "Workspace", "Player" } },
			{ kind = "clickPart", path = { "Workspace", "Folder", "Player" } },
			{ kind = "clickPart", path = { "Workspace", "Other", "Player" } },
		})
		expect(source).toContain(
			'local instance1ModelEnd = game:GetService("ReplicatedStorage"):WaitForChild("1 Model"):WaitForChild("end") :: BasePart'
		)
		expect(source).toContain('local player2 = workspace:WaitForChild("Player") :: BasePart')
		expect(source).toContain("local folderPlayer =")
		expect(source).toContain("local otherPlayer =")
	end)
end)
