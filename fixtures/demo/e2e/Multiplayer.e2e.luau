--!strict
-- Two players: one acts, the server decides, and both screens agree.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

-- Runs on a client when a test asks: reads something only that client can see.
local readCoinsLabel = Playthrough.clientFunction("readCoinsLabel", function(): string
	local gui = game:GetService("Players").LocalPlayer.PlayerGui:WaitForChild("DemoGui")
	return (gui :: any).Coins.Text
end)

return Playthrough.spec({ clients = 2 }, function()
	test("a coin collected by one player counts for everyone", function(session)
		local alice, bob = session:client(1), session:client(2)
		alice:getByTestId("collect"):click()
		alice:getByTestId("collect"):click()
		expect(alice:getByTestId("coins")).toHaveText("Coins: 2")
		expect(bob:getByTestId("coins")).toHaveText("Coins: 0")
		expect(bob:getByTestId("total")).toHaveText("Total: 2")
		-- The server's own state agrees with what the screens show.
		expect(alice.player:GetAttribute("Coins")).toBe(2)
		expect(bob:call(readCoinsLabel)).toBe("Coins: 0")
	end)

	test("a third player who joins late sees the total", function(session)
		local carol = session:addClients(1)[1]
		expect(carol:getByTestId("total")).toHaveText("Total: 2")
	end)
end)
