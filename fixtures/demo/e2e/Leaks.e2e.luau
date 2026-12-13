--!strict
-- Leak checks: an action run many times must not leave instances behind, on the server or a client.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("opening and closing the shop over and over leaves nothing behind", function(session)
		local player = session:client(1)
		local shop = player:getByTestId("shop")
		session:expectNoLeaks(function()
			player:getByRole("button", { name = "Shop" }):click()
			expect(shop).toBeVisible()
			shop:getByTestId("close-shop"):click()
			expect(shop).toBeHidden()
		end, { rounds = 5, settle = 0.5 })
	end)

	test("an action that leaves a part behind each time is caught, with where the parts are", function(session)
		local folder = Instance.new("Folder")
		folder.Name = "Leaky"
		folder.Parent = workspace
		expect(function()
			session:expectNoLeaks(function()
				Instance.new("Part").Parent = folder
			end, { rounds = 5, settle = 0.2 })
		end).toThrow("Workspace.Leaky › Part +5")
		folder:Destroy()
	end)
end)
