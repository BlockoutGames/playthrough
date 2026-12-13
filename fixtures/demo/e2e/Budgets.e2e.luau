--!strict
-- Perf budgets: generous budgets the demo stays under, measured on both clients through each
-- test, and toFinishWithin on the server.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({
	clients = 2,
	budgets = { frameTime = 250, memory = 300, dataSent = 200 },
}, function()
	test("scrolling the shop stays within budget on both clients", function(session)
		for index = 1, 2 do
			local player = session:client(index)
			player:getByTestId("open-shop"):click()
			player:getByText("Sword 20", { exact = true }):click()
			expect(player:getByTestId("bought")).toHaveText("Bought Sword 20")
		end
	end)

	test("a click and its answer finish within two seconds", function(session)
		local player = session:client(1)
		expect(function()
			player:getByTestId("collect"):click()
			expect(player:getByTestId("coins")).toHaveText("Coins: 1")
		end).toFinishWithin(2)
	end)
end)
