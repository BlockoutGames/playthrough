--!strict
-- Worlds on one cloud: a shared clock, MessagingService across them and MemoryStoreService.
local Mock = require("../../../../packages/runtime/src/Shared/Doubles/Mock")
local Playthrough = require("../../../../packages/runtime/src")
local world = require("../../../../packages/cli/src/unit/world")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

local function server(cloud: any?, options: any?): any
	local given = table.clone(options or {})
	given.cloud = cloud
	return world.new({ runtime = "packages/runtime/src" }, given, Mock)
end

return Playthrough.spec(function()
	describe("cloud", function()
		test("gives its worlds one clock, and every advance runs every world's frames", function()
			local cloud = world.cloud()
			local a, b = server(cloud), server(cloud)
			local beats = { a = 0, b = 0 }
			a.game:GetService("RunService").Heartbeat:Connect(function()
				beats.a += 1
			end)
			b.game:GetService("RunService").Heartbeat:Connect(function()
				beats.b += 1
			end)
			a:advance(1)
			expect(beats).toEqual({ a = 60, b = 60 })
			local late = server(cloud)
			late.game:GetService("RunService").Heartbeat:Connect(function()
				beats.late = (beats.late or 0) + 1
			end)
			b:advance(0.5)
			expect(beats).toEqual({ a = 90, b = 90, late = 30 })
		end)

		test("refuses what is not a cloud, and gives a world with none its own", function()
			expect(function()
				server({})
			end).toThrow("cloud is a Playthrough.cloud()")
			local a, b = server(), server()
			expect(a:dataStores()).never.toBe(b:dataStores())
		end)

		test("stops a closed world's frames", function()
			local cloud = world.cloud()
			local a, b = server(cloud), server(cloud)
			local beats = 0
			a.game:GetService("RunService").Heartbeat:Connect(function()
				beats += 1
			end)
			a:close()
			b:advance(1)
			expect(beats).toBe(0)
		end)

		test("shares its DataStores between worlds", function()
			local cloud = world.cloud()
			local a, b = server(cloud), server(cloud)
			a.game:GetService("DataStoreService"):GetDataStore("Saves"):SetAsync("1", { coins = 5 })
			expect(b.game:GetService("DataStoreService"):GetDataStore("Saves"):GetAsync("1")).toEqual({ coins = 5 })
		end)
	end)

	describe("MessagingService", function()
		test("delivers a publish to every subscription on the cloud at the next advance", function()
			local cloud = world.cloud()
			local a, b = server(cloud), server(cloud)
			local got: { any } = {}
			local connection = b.game:GetService("MessagingService"):SubscribeAsync("news", function(message)
				table.insert(got, message)
			end)
			a.game:GetService("MessagingService"):SubscribeAsync("news", function(message)
				table.insert(got, message)
			end)
			local data = { text = "hi" }
			a.game:GetService("MessagingService"):PublishAsync("news", data)
			data.text = "changed"
			expect(#got).toBe(0)
			a:advance(0)
			expect(#got).toBe(2)
			expect(got[1].Data).toEqual({ text = "hi" })
			expect(type(got[1].Sent)).toBe("number")
			connection:Disconnect()
			expect(connection.Connected).toBe(false)
			a.game:GetService("MessagingService"):PublishAsync("news", 1)
			a:advance(0)
			expect(#got).toBe(3)
		end)

		test("is the server's only", function()
			local client = server(nil, { side = "client" })
			expect(function()
				client.game:GetService("MessagingService"):PublishAsync("news", 1)
			end).toThrow("can only be called from the server")
		end)
	end)

	describe("MemoryStoreService", function()
		test("shares hash maps across the cloud, expiring on its clock", function()
			local cloud = world.cloud()
			local a, b = server(cloud), server(cloud)
			local map = a.game:GetService("MemoryStoreService"):GetHashMap("Cache")
			expect(map.ClassName).toBe("MemoryStoreHashMap")
			expect(map:SetAsync("k", { n = 1 }, 10)).toBe(true)
			expect(map:SetAsync("k", { n = 2 }, 10)).toBe(false)
			local other = b.game:GetService("MemoryStoreService"):GetHashMap("Cache")
			expect(other:GetAsync("k")).toEqual({ n = 2 })
			expect(other:UpdateAsync("k", function(value: any)
				return { n = value.n + 1 }
			end, 10)).toEqual({ n = 3 })
			expect(other:UpdateAsync("k", function()
				return nil
			end, 10)).toBeNil()
			a:advance(10)
			expect(map:GetAsync("k")).toBeNil()
			expect(function()
				map:SetAsync("k", 1, 0)
			end).toThrow("expiration")
		end)

		test("orders a sorted map by sort key, then key, with exclusive bounds", function()
			local map = server().game:GetService("MemoryStoreService"):GetSortedMap("Board")
			map:SetAsync("c", "C", 60, 2)
			map:SetAsync("a", "A", 60, 2)
			map:SetAsync("b", "B", 60, 1)
			map:SetAsync("z", "Z", 60, "s")
			map:SetAsync("n", "N", 60)
			local function keys(items: { any }): string
				local list = {}
				for _, item in items do
					table.insert(list, item.key)
				end
				return table.concat(list)
			end
			expect(keys(map:GetRangeAsync(Enum.SortDirection.Ascending, 10))).toBe("baczn")
			expect(keys(map:GetRangeAsync(Enum.SortDirection.Descending, 2))).toBe("nz")
			expect(keys(map:GetRangeAsync(Enum.SortDirection.Ascending, 10, { sortKey = 1 }))).toBe("aczn")
			expect(
				keys(map:GetRangeAsync(Enum.SortDirection.Ascending, 10, { key = "a", sortKey = 2 }, { sortKey = "s" }))
			).toBe("c")
			local value, sortKey = map:GetAsync("b")
			expect(value).toBe("B")
			expect(sortKey).toBe(1)
		end)

		test("reads a queue by priority, hiding what was read until it is removed or reappears", function()
			local w = server()
			local queue = w.game:GetService("MemoryStoreService"):GetQueue("Lobby", 5)
			queue:AddAsync("low", 60)
			queue:AddAsync("high", 60, 10)
			queue:AddAsync("low2", 60)
			local values, id = queue:ReadAsync(2)
			expect(values).toEqual({ "high", "low" })
			expect((queue:ReadAsync(2))).toEqual({ "low2" })
			expect((queue:ReadAsync(5, true))).toBeNil()
			queue:RemoveAsync(id)
			w:advance(5)
			expect((queue:ReadAsync(5))).toEqual({ "low2" })
		end)

		test("lets a stub make a structure's calls fail", function()
			local w = server()
			w:stub("MemoryStoreHashMap", "UpdateAsync", function()
				error("MemoryStore: request throttled", 0)
			end)
			local map = w.game:GetService("MemoryStoreService"):GetHashMap("Cache")
			expect(function()
				map:UpdateAsync("k", function()
					return 1
				end, 10)
			end).toThrow("throttled")
		end)
	end)
end)
