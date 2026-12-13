--!strict
-- Seeded saves: the spec starts the first player from a save, the second from none, and reads
-- back what the game saved.

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({
	clients = 2,
	-- In a Studio test, player n is Player{n} with UserId -n.
	dataStores = { PlayerData = { ["Player_-1"] = { coins = 500 } } },
}, function()
	test("each player starts from the save the spec gave them", function(session)
		local alice, bob = session:client(1), session:client(2)
		expect(alice.player.UserId).toBe(-1)
		expect(alice:getByTestId("coins")).toHaveText("Coins: 500")
		expect(bob:getByTestId("coins")).toHaveText("Coins: 0")
	end)

	test("what the game saved is read back from the session", function(session)
		local alice = session:client(1)
		alice:getByTestId("collect"):click()
		expect(alice:getByTestId("coins")).toHaveText("Coins: 501")
		expect
			.poll(function()
				return (session:dataStore("PlayerData"):GetAsync("Player_-1"))
			end)
			.toEqual({ coins = 501 })
	end)
end)
