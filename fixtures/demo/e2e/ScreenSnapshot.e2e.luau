--!strict
-- toMatchScreenSnapshot on the demo's shop window. The first local run writes
-- e2e/__snapshots__/ScreenSnapshot.e2e.snap.luau; commit it, as CI will not write it.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("the shop window's outline", function(session)
		local player = session:client(1)
		player:getByTestId("open-shop"):click()
		-- Title, Close, Locked (disabled), Bought and the 20 items in LayoutOrder; no positions.
		expect(player:getByTestId("shop")).toMatchScreenSnapshot()
	end)

	test("two snapshots in one test, named", function(session)
		local player = session:client(1)
		player:getByTestId("open-shop"):click()
		local shop = player:getByTestId("shop")
		expect(shop).toMatchScreenSnapshot("before buying")
		player:getByText("Sword 3", { exact = true }):click()
		-- Waits for the outline to show the purchase before it compares.
		expect(shop).toMatchScreenSnapshot("after buying")
	end)
end)
