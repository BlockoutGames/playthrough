--!strict
-- Ordered DataStores in the in-memory stores: seeded from dataStores, sorted into pages, and the
-- same store for the game and the test.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Playthrough = require("../../../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({
	dataStores = { Wins = { ["-1"] = 12, ["-2"] = 30, ["-3"] = 5 } },
}, function()
	test("the top players come first, a page at a time", function()
		local wins = Playthrough.dataStores():GetOrderedDataStore("Wins")
		local pages = wins:GetSortedAsync(false, 2)
		expect(pages:GetCurrentPage()).toEqual({ { key = "-2", value = 30 }, { key = "-1", value = 12 } })
		expect(pages.IsFinished).toBe(false)
		pages:AdvanceToNextPageAsync()
		expect(pages:GetCurrentPage()).toEqual({ { key = "-3", value = 5 } })
		expect(pages.IsFinished).toBe(true)
	end)

	test("the game's store is the test's, and values are integers", function()
		local gameStores = require(ReplicatedStorage:WaitForChild("Playthrough"):WaitForChild("DataStores")) :: any
		-- 5 + 30 puts -3 above -2's 30.
		gameStores:GetOrderedDataStore("Wins"):IncrementAsync("-3", 30)
		local top = Playthrough.dataStores():GetOrderedDataStore("Wins"):GetSortedAsync(false, 1):GetCurrentPage()
		expect(top).toEqual({ { key = "-3", value = 35 } })
		expect(function()
			gameStores:GetOrderedDataStore("Wins"):SetAsync("-4", 1.5)
		end).toThrow("OrderedDataStore values are integers")
	end)
end)
