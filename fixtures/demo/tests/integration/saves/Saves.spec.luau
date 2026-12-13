--!strict
-- Integration with seeded saves: the in-memory DataStores start from the spec's dataStores, and
-- the game's store and the session's are one. Every file starts from its own seeds, though the
-- server is shared with the other files.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Playthrough = require("../../../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({
	dataStores = { PlayerData = { Player_7 = { coins = 42 } } },
}, function()
	test("the seeded save is there, for the game and the test", function(session)
		local gameStores = require(ReplicatedStorage:WaitForChild("Playthrough"):WaitForChild("DataStores")) :: any
		expect(gameStores:GetDataStore("PlayerData"):GetAsync("Player_7")).toEqual({ coins = 42 })
		expect(session:dataStore("PlayerData"):GetAsync("Player_7")).toEqual({ coins = 42 })
	end)

	test("a save the test writes is read back", function(session)
		local store = session:dataStore("PlayerData")
		store:UpdateAsync("Player_7", function(old)
			return { coins = old.coins + 1 }
		end)
		expect(store:GetAsync("Player_7")).toEqual({ coins = 43 })
		-- Written by the earlier file in this session, if it ran first; gone, because every file reseeds.
		expect((store:GetAsync("Player_9"))).toBeNil()
	end)
end)
