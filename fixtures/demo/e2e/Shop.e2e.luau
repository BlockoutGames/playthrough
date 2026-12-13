--!strict
-- One player: opening and closing a window, scrolling a list to an item, a disabled button,
-- and a text box with Enter.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

return Playthrough.spec({ clients = 1 }, function()
	describe("the shop", function()
		test("opens and closes", function(session)
			local player = session:client(1)
			local shop = player:getByTestId("shop")
			expect(shop).toBeHidden()
			player:getByRole("button", { name = "Shop" }):click()
			expect(shop).toBeVisible()
			expect(shop:getByText("Shop", { exact = true })).toBeVisible()
			shop:getByTestId("close-shop"):click()
			expect(shop).toBeHidden()
		end)

		test("an item below the fold is scrolled to and bought", function(session)
			local player = session:client(1)
			player:getByTestId("open-shop"):click()
			player:getByText("Sword 18", { exact = true }):click()
			expect(player:getByTestId("bought")).toHaveText("Bought Sword 18")
		end)

		test("a locked button cannot be clicked", function(session)
			local player = session:client(1)
			player:getByTestId("open-shop"):click()
			expect(player:getByTestId("locked")).toBeDisabled()
			expect(player:getByRole("button", { name = "Sword" })).toHaveCount(20)
		end)
	end)

	test("typing a name and pressing Enter greets the player", function(session)
		local player = session:client(1)
		local name = player:getByTestId("name")
		name:fill("Ada", { submit = true })
		expect(player:getByTestId("greeting")).toHaveText("Hello, Ada!")
		name:fill("Grace")
		player:getByTestId("save-name"):click()
		expect(player:getByTestId("greeting")).toContainText("Grace")
		name:type(" Hopper")
		player:getByTestId("save-name"):click()
		expect(player:getByTestId("greeting")).toHaveText("Hello, Grace Hopper!")
	end)
end)
