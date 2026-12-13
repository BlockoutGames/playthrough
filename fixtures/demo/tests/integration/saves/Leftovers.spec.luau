--!strict
-- Runs before Saves.spec.luau (files go in path order) and writes a save it never cleans up:
-- Saves.spec.luau checks the next file does not see it.

local Playthrough = require("../../../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a save left behind", function(session)
		session:dataStore("PlayerData"):SetAsync("Player_9", { coins = 1 })
		expect(session:dataStore("PlayerData"):GetAsync("Player_9")).toEqual({ coins = 1 })
	end)
end)
