--!strict
local DataStores = require("../../../packages/runtime/src/Server/DataStores")
local Playthrough = require("../../../packages/runtime/src")
local Spec = require("../../../packages/runtime/src/Shared/Spec/Spec")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a seeded save is read back, and a copy each time", function()
		local seeds = { PlayerData = { ["Player_-1"] = { coins = 500, items = { "sword" } } } }
		local store = DataStores.new(seeds):GetDataStore("PlayerData")
		local save = store:GetAsync("Player_-1")
		expect(save).toEqual({ coins = 500, items = { "sword" } })
		save.coins = 0
		seeds.PlayerData["Player_-1"].coins = 1
		expect(store:GetAsync("Player_-1").coins).toBe(500)
		expect((store:GetAsync("Player_-2"))).toBeNil()
	end)

	test("set, update, increment and remove, with number keys read as strings", function()
		local service = DataStores.new()
		local store = service:GetDataStore("Stats")
		store:SetAsync(7, { wins = 1 })
		expect((service:GetDataStore("Stats"):GetAsync("7"))).toEqual({ wins = 1 })
		local updated = store:UpdateAsync("7", function(old)
			old.wins += 1
			return old
		end)
		expect(updated).toEqual({ wins = 2 })
		local cancelled = store:UpdateAsync("7", function()
			return nil
		end)
		expect(cancelled).toBeNil()
		expect((store:GetAsync("7"))).toEqual({ wins = 2 })
		expect(store:IncrementAsync("visits")).toBe(1)
		expect(store:IncrementAsync("visits", 4)).toBe(5)
		expect((store:RemoveAsync("7"))).toEqual({ wins = 2 })
		expect((store:GetAsync("7"))).toBeNil()
	end)

	test("a scope is its own store, and global is no scope", function()
		local service = DataStores.new()
		service:GetDataStore("Data", "beta"):SetAsync("k", 1)
		service:GetDataStore("Data", "global"):SetAsync("k", 2)
		expect((service:GetDataStore("Data"):GetAsync("k"))).toBe(2)
		expect((service:GetDataStore("Data", "beta"):GetAsync("k"))).toBe(1)
	end)

	test("a value DataStores would refuse fails with where it is", function()
		local store = DataStores.new():GetDataStore("Data")
		expect(function()
			store:SetAsync("k", { inventory = { print } })
		end).toThrow("k.inventory.1 is a function")
		expect(function()
			store:SetAsync("n", "text")
			store:IncrementAsync("n")
		end).toThrow("not a number")
	end)

	test("the spec option is checked as the spec loads", function()
		local ok = Spec.define({ dataStores = { PlayerData = { ["Player_-1"] = {} } } }, function() end)
		expect(ok.options.dataStores).toBeTruthy()
		expect(function()
			Spec.define({ dataStores = { PlayerData = { [1] = {} } } :: any }, function() end)
		end).toThrow("keys are strings")
		expect(function()
			Spec.define({ dataStores = { PlayerData = 5 } :: any }, function() end)
		end).toThrow("store name = { key = value }")
	end)
end)
