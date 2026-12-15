--!strict
-- DataStoreService in a stage: the in-memory stores of the DataStores module the host passes in
-- (Playthrough's is packages/runtime/src/Server/DataStores.luau, the one its integration specs
-- get), one set per cloud; stage:dataStores() gives them with their
-- levers. Keeps what that module keeps (versions, key info and metadata, listing, budgets,
-- failures), plus DataStoreSetOptions' and DataStoreIncrementOptions' SetMetadata and
-- GetMetadata and DataStoreOptions:SetExperimentalFeatures (accepted, changes nothing). Server
-- only. A store is a table, not an Instance: make its calls fail with stage:dataStores().fail.

local Engine = require("../engine")

return function(engine: Engine.Engine)
	local stores = engine.cloud.dataStores
	local metadata: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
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
		GetRequestBudgetForRequestType = function(_, requestType: any): number
			serverOnly()
			return stores:GetRequestBudgetForRequestType(requestType)
		end,
		ListDataStoresAsync = function(_, prefix: string?, pageSize: number?): any
			serverOnly()
			return stores:ListDataStoresAsync(prefix, pageSize)
		end,
	})
	local options = {
		SetMetadata = function(self: any, value: { [string]: any })
			metadata[engine.membrane.real(self)] = table.clone(value)
		end,
		GetMetadata = function(self: any): { [string]: any }
			return table.clone(metadata[engine.membrane.real(self)] or {})
		end,
	}
	engine.builtin("DataStoreSetOptions", options)
	engine.builtin("DataStoreIncrementOptions", options)
	engine.builtin("DataStoreOptions", {
		SetExperimentalFeatures = function() end,
	})
end
