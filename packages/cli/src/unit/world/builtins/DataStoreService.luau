--!strict
-- DataStoreService in a world: the runtime's in-memory stores (packages/runtime/src/Server/DataStores.luau),
-- the ones integration specs get, one set per world. Keeps what that module keeps: GetDataStore
-- and GetOrderedDataStore with GetAsync, SetAsync, UpdateAsync, RemoveAsync, IncrementAsync and
-- GetSortedAsync. Server only. Does not claim failures, versions, budgets or key listing.

local DataStores = require("../../../../../runtime/src/Server/DataStores")
local Engine = require("../engine")

return function(engine: Engine.Engine)
	local stores = DataStores.new()
	local function serverOnly()
		if engine.side ~= "server" then
			error("DataStoreService can't be used from the client", 3)
		end
	end
	engine.builtin("DataStoreService", {
		GetDataStore = function(_, name: string, scope: string?): any
			serverOnly()
			return stores:GetDataStore(name, scope)
		end,
		GetOrderedDataStore = function(_, name: string, scope: string?): any
			serverOnly()
			return stores:GetOrderedDataStore(name, scope)
		end,
	})
end
