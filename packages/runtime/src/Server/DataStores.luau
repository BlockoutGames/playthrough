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
-- IncrementAsync; GetOrderedDataStore adds GetSortedAsync, with integer values only. shortcut:
-- no versions, key listing or budgets; add them when a game needs them in a test.

local DataStores = {}

export type Store = {
	GetAsync: (self: Store, key: string | number) -> (any, nil),
	SetAsync: (self: Store, key: string | number, value: any, userIds: { number }?, options: any?) -> string,
	UpdateAsync: (self: Store, key: string | number, transform: (old: any, info: nil) -> any) -> (any, nil),
	RemoveAsync: (self: Store, key: string | number) -> (any, nil),
	IncrementAsync: (self: Store, key: string | number, delta: number?) -> number,
}

export type Entry = { key: string, value: number }

-- Roblox's DataStorePages: one page of entries at a time.
export type Pages = {
	IsFinished: boolean,
	GetCurrentPage: (self: Pages) -> { Entry },
	AdvanceToNextPageAsync: (self: Pages) -> (),
}

export type OrderedStore = Store & {
	GetSortedAsync: (
		self: OrderedStore,
		ascending: boolean,
		pageSize: number,
		minValue: number?,
		maxValue: number?
	) -> Pages,
}

export type Service = {
	GetDataStore: (self: Service, name: string, scope: string?) -> Store,
	GetOrderedDataStore: (self: Service, name: string, scope: string?) -> OrderedStore,
}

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

local function integer(value: any): boolean
	return type(value) == "number" and value % 1 == 0 -- false for NaN and infinities too
end

-- A new set of stores holding `seeds`.
function DataStores.new(seeds: Seeds?): Service
	local stores: { [string]: { [string]: any } } = {}

	-- Empties every store and lays `given` in. In place: a store the game already holds sees it.
	local function seed(given: Seeds?)
		for _, data in stores do
			table.clear(data)
		end
		for name, entries in (given or {}) :: Seeds do
			if type(entries) ~= "table" then
				error(`dataStores.{name} must be a table of key = value`, 0)
			end
			local data = stores[name] or {}
			stores[name] = data
			for key, value in copy(entries, `dataStores.{name}`) do
				data[key] = value
			end
		end
	end
	seed(seeds)

	local function dataOf(name: string, scope: string?): { [string]: any }
		-- Real DataStores share the "global" scope with no scope given.
		local id = if scope ~= nil and scope ~= "global" then `{name}/{scope}` else name
		local data = stores[id] or {}
		stores[id] = data
		return data
	end

	local function open(name: string, scope: string?): Store
		local data = dataOf(name, scope)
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

	-- An ordered store reads and writes the data of the plain store with its name and scope, so
	-- one `dataStores` seed fills either. shortcut: Roblox keeps the two apart; split them if a
	-- game uses both kinds under one name.
	local function openOrdered(name: string, scope: string?): OrderedStore
		local data = dataOf(name, scope)
		local plain = open(name, scope)
		local function checked(method: string, key: string | number, value: any)
			if not integer(value) then
				error(`{method}: OrderedDataStore values are integers; {key} was given {typeof(value)} {value}`, 0)
			end
		end
		local store = {}
		store.GetAsync = plain.GetAsync
		store.RemoveAsync = plain.RemoveAsync
		function store.SetAsync(_, key: string | number, value: any)
			checked("SetAsync", key, value)
			plain:SetAsync(key, value)
			return nil -- ordered stores keep no versions
		end
		function store.UpdateAsync(_, key: string | number, transform: (any, nil) -> any)
			return plain:UpdateAsync(key, function(old, info)
				local new = transform(old, info)
				if new ~= nil then
					checked("UpdateAsync", key, new)
				end
				return new
			end)
		end
		function store.IncrementAsync(_, key: string | number, delta: number?)
			if delta ~= nil then
				checked("IncrementAsync", key, delta)
			end
			return plain:IncrementAsync(key, delta)
		end
		-- Every entry in [minValue, maxValue] (both optional, both inclusive), sorted by value and,
		-- for equal values, by key (Roblox does not say how it orders ties), in pages of pageSize.
		function store.GetSortedAsync(_, ascending: boolean, pageSize: number, minValue: number?, maxValue: number?)
			if not integer(pageSize) or pageSize < 1 or pageSize > 100 then
				error(`GetSortedAsync: PageSize must be within a predefined range (1 to 100), got {pageSize}`, 0)
			elseif minValue ~= nil and not integer(minValue) then
				error("GetSortedAsync: MinValue must be an integer", 0)
			elseif maxValue ~= nil and not integer(maxValue) then
				error("GetSortedAsync: MaxValue must be an integer", 0)
			elseif minValue ~= nil and maxValue ~= nil and maxValue < minValue then
				error("GetSortedAsync: MaxValue must be greater than or equal to MinValue", 0)
			end
			local entries: { Entry } = {}
			for key, value in data do
				checked("GetSortedAsync", key, value)
				if (minValue == nil or value >= minValue) and (maxValue == nil or value <= maxValue) then
					table.insert(entries, { key = key, value = value })
				end
			end
			table.sort(entries, function(a, b)
				if a.value ~= b.value then
					return if ascending then a.value < b.value else a.value > b.value
				end
				return a.key < b.key
			end)
			local first = 1
			local pages = { IsFinished = #entries <= pageSize }
			function pages.GetCurrentPage(_): { Entry }
				local page = {}
				for index = first, math.min(first + pageSize - 1, #entries) do
					table.insert(page, table.clone(entries[index]))
				end
				return page
			end
			function pages.AdvanceToNextPageAsync(self: Pages)
				if self.IsFinished then
					error("AdvanceToNextPageAsync: No pages to advance to", 0)
				end
				first += pageSize
				self.IsFinished = first + pageSize > #entries
			end
			return pages :: any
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
	function service.GetOrderedDataStore(_, name: string, scope: string?): OrderedStore
		if type(name) ~= "string" then
			error("GetOrderedDataStore(name) takes the store's name", 2)
		end
		return openOrdered(name, scope)
	end
	service._seed = seed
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

-- Starts the session's stores over from `seeds`: an integration session does this before each
-- spec file, so every file starts from its own saves even though the server is shared.
function DataStores.reseed(seeds: Seeds?)
	(DataStores.shared() :: any)._seed(seeds)
end

return DataStores
