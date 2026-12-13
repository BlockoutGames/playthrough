--!strict
-- An in-memory stand-in for DataStoreService, so a game's saves work in the test place (a local
-- file with no universe, where Roblox's DataStores are not available) and a spec can start each
-- player from a given save. The spec's `dataStores` option seeds it; everything is gone when the
-- session ends, so nothing reaches the live keys.
--
-- The game picks it up only in a test build, where the folder ReplicatedStorage.Playthrough exists:
--
--   local testing = ReplicatedStorage:FindFirstChild("Playthrough")
--   local DataStoreService = if testing then require(testing.DataStores) :: any else game:GetService("DataStoreService")
--
-- It has GetDataStore and, on each store, GetAsync, SetAsync, UpdateAsync, RemoveAsync and
-- IncrementAsync. shortcut: no ordered stores, versions, key listing or budgets; add them when a
-- game needs them in a test.

local DataStores = {}

export type Store = {
	GetAsync: (self: Store, key: string | number) -> (any, nil),
	SetAsync: (self: Store, key: string | number, value: any, userIds: { number }?, options: any?) -> string,
	UpdateAsync: (self: Store, key: string | number, transform: (old: any, info: nil) -> any) -> (any, nil),
	RemoveAsync: (self: Store, key: string | number) -> (any, nil),
	IncrementAsync: (self: Store, key: string | number, delta: number?) -> number,
}

export type Service = { GetDataStore: (self: Service, name: string, scope: string?) -> Store }

export type Seeds = { [string]: { [string]: any } } -- store name -> key -> saved value

local SAVABLE = { ["nil"] = true, boolean = true, number = true, string = true, table = true }

-- A deep copy, so neither the game nor a test can change a saved value without saving it; a
-- value DataStores would refuse (an Instance, a Vector3, a function) fails here the same way.
local function copy(value: any, path: string): any
	local kind = typeof(value)
	if not SAVABLE[kind] then
		error(`{path} is a {kind}, which DataStores cannot save`, 0)
	end
	if kind ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item, `{path}.{key}`)
	end
	return result
end

-- A new set of stores holding `seeds`.
function DataStores.new(seeds: Seeds?): Service
	local stores: { [string]: { [string]: any } } = {}
	local given: Seeds = seeds or {}
	for name, entries in given do
		if type(entries) ~= "table" then
			error(`dataStores.{name} must be a table of key = value`, 0)
		end
		stores[name] = copy(entries, `dataStores.{name}`)
	end

	local function open(name: string, scope: string?): Store
		-- Real DataStores share the "global" scope with no scope given.
		local id = if scope ~= nil and scope ~= "global" then `{name}/{scope}` else name
		local data = stores[id] or {}
		stores[id] = data
		local store = {}
		function store.GetAsync(_, key: string | number)
			return copy(data[tostring(key)], tostring(key)), nil
		end
		function store.SetAsync(_, key: string | number, value: any)
			data[tostring(key)] = copy(value, tostring(key))
			return ""
		end
		function store.UpdateAsync(_, key: string | number, transform: (any, nil) -> any)
			local new = transform(copy(data[tostring(key)], tostring(key)), nil)
			-- Returning nil from the transform cancels the update, as it does live.
			if new ~= nil then
				data[tostring(key)] = copy(new, tostring(key))
			end
			return copy(new, tostring(key)), nil
		end
		function store.RemoveAsync(_, key: string | number)
			local old = data[tostring(key)]
			data[tostring(key)] = nil
			return old, nil
		end
		function store.IncrementAsync(_, key: string | number, delta: number?)
			local current = data[tostring(key)] or 0
			if type(current) ~= "number" then
				error(`IncrementAsync: {key} holds a {typeof(current)}, not a number`, 2)
			end
			data[tostring(key)] = current + (delta or 1)
			return data[tostring(key)]
		end
		return store :: any
	end

	local service = {}
	function service.GetDataStore(_, name: string, scope: string?): Store
		if type(name) ~= "string" then
			error("GetDataStore(name) takes the store's name", 2)
		end
		return open(name, scope)
	end
	return service :: any
end

local current: Service? = nil

-- The session's stores, seeded from the running spec's `dataStores` option: one set for the game
-- and the tests alike. Server only.
function DataStores.shared(): Service
	if current == nil then
		local args = game:GetService("StudioTestService"):GetTestArgs()
		current = DataStores.new(if type(args) == "table" then args.dataStores else nil)
	end
	return current :: Service
end

return DataStores
