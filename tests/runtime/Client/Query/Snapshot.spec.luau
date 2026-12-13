--!strict
local Playthrough = require("../../../../packages/runtime/src")
local Snapshot = require("../../../../packages/runtime/src/Client/Query/Snapshot")
local gui = require("./gui")
local test, expect = Playthrough.test, Playthrough.expect

local function shop(): Instance
	-- Made in the order a script might add them, not the order they show in.
	return gui("ScreenGui", { Name = "Shop" }, {
		gui("Frame", { Name = "List", BackgroundTransparency = 1 }, {
			gui("TextButton", { Name = "Shield", Text = "Shield 30", LayoutOrder = 2 }),
			gui("TextButton", { Name = "Sword", Text = "Sword 50", LayoutOrder = 1 }),
			gui("TextLabel", { Name = "Header", Text = "Items", LayoutOrder = 0 }),
		}),
		gui("TextLabel", { Name = "Coins", Text = "Coins: 120" }),
		gui("TextLabel", { Name = "8B2F0C1A-55E3-4D7B-9C1E-0F6A2B3C4D5E", Text = "Gift" }),
		gui("TextButton", { Name = "Secret", Text = "hidden", Visible = false }),
		gui("TextButton", { Name = "Close", Text = "X" }),
	})
end

return Playthrough.spec(function()
	test("the stable outline sorts siblings and masks GUIDs, so it is the same every run", function()
		local screen: any = shop()
		screen.Coins:SetAttribute("TestId", "shop.coins")
		screen.Close:SetAttribute("Disabled", true)
		expect(Snapshot.outline(screen, true)).toBe(table.concat({
			"- ScreenGui Shop",
			'  - TextLabel "Gift" #<guid>',
			'  - TextButton "X" #Close (disabled)',
			'  - TextLabel "Coins: 120" #Coins [TestId=shop.coins]',
			'  - TextLabel "Items" #Header',
			'  - TextButton "Sword 50" #Sword',
			'  - TextButton "Shield 30" #Shield',
		}, "\n"))
	end)

	test("the trace's outline keeps the tree's order", function()
		local outline = Snapshot.outline(shop())
		expect(outline).toContain('- TextButton "Shield 30" #Shield\n  - TextButton "Sword 50" #Sword')
		expect(outline).toContain("#8B2F0C1A-55E3-4D7B-9C1E-0F6A2B3C4D5E")
	end)

	test("an element with nothing shown inside says so", function()
		local empty = gui(
			"Frame",
			{ Name = "Empty" },
			{ gui("TextLabel", { Name = "Off", Text = "x", Visible = false }) }
		)
		expect(Snapshot.outline(empty, true)).toBe("(nothing on screen)")
	end)
end)
