--!strict
-- Mock functions, as Jest-Lua's jest.fn and jest.spyOn make them: a callable that records each
-- call's arguments and result, with a stand-in implementation or return value. The expect
-- matchers toHaveBeenCalled, toHaveBeenCalledWith and the rest read what it recorded.
--
--   local mock, fn = Mock.fn()        -- `mock` is callable; `fn` is a plain function for APIs
--   mock.mockReturnValue(3)           -- that refuse callable tables. Both record the same calls.
--   fn("a")
--   mock.mock.calls                   -- { { "a" } }; each call's `n` is its argument count,
--                                     -- trailing nils included (unseen by equality)
--
-- Methods work with a dot or a colon, as in Jest-Lua. Pure: Lune runs it.

local Mock = {}

export type Result = { type: "return" | "throw", value: any }
export type Call = { [number]: any, n: number }
export type Record = { calls: { Call }, results: { Result }, lastCall: Call? }

-- Every mock, by the mock object and by its plain function. Weak both ways: an entry's value
-- refers to its key, so weak keys alone would keep every mock, and all it recorded, for the run.
local registry: { [any]: any } = setmetatable({}, { __mode = "kv" }) :: any
local all: { any } = setmetatable({}, { __mode = "v" }) :: any

-- The mock behind a value (the mock object or its plain function), or nil.
function Mock.lookup(value: any): any
	return registry[value]
end

function Mock.isMock(value: any): boolean
	return registry[value] ~= nil
end

function Mock.fn(implementation: ((...any) -> ...any)?): (any, (...any) -> ...any)
	local object: any = {}
	local default: ((...any) -> ...any)? = implementation
	local once: { (...any) -> ...any } = {}
	object.mock = { calls = {}, results = {}, lastCall = nil } :: Record

	local function invoke(...: any): ...any
		local record: Record = object.mock
		-- `n` on the metatable: read as args.n, left out of toEqual and toHaveBeenCalledWith.
		local args: Call = setmetatable({ ... }, { __index = { n = select("#", ...) } }) :: any
		table.insert(record.calls, args)
		record.lastCall = args
		local use = table.remove(once, 1) or default
		if use == nil then
			table.insert(record.results, { type = "return", value = nil })
			return
		end
		local out = table.pack(pcall(use, ...))
		if not out[1] then
			table.insert(record.results, { type = "throw", value = out[2] })
			error(out[2], 0)
		end
		table.insert(record.results, { type = "return", value = out[2] })
		return table.unpack(out, 2, out.n)
	end

	-- A method called with a colon passes the mock first; drop it so both forms work.
	local function method(body: (...any) -> ())
		return function(first: any, ...: any)
			if first == object then
				body(...)
			else
				body(first, ...)
			end
			return object
		end
	end

	object.mockImplementation = method(function(fn)
		default = fn
	end)
	object.mockImplementationOnce = method(function(fn)
		table.insert(once, fn)
	end)
	object.mockReturnValue = method(function(value)
		default = function()
			return value
		end
	end)
	object.mockReturnValueOnce = method(function(value)
		table.insert(once, function()
			return value
		end)
	end)
	object.mockClear = method(function()
		object.mock.calls = {}
		object.mock.results = {}
		object.mock.lastCall = nil
	end)
	object.mockReset = method(function()
		object.mockClear()
		default = nil
		table.clear(once)
	end)
	object.mockRestore = method(function()
		object.mockReset()
	end)
	object.getMockImplementation = function()
		return default
	end

	setmetatable(object, {
		__call = function(_, ...)
			return invoke(...)
		end,
	})
	registry[object] = object
	registry[invoke] = object
	table.insert(all, object)
	return object, invoke
end

-- Replaces `target[key]` with a mock that calls the original; mockRestore puts it back.
function Mock.spyOn(target: { [any]: any }, key: any): any
	local original = target[key]
	if type(original) ~= "function" and not Mock.isMock(original) then
		error(`spyOn: {tostring(key)} is not a function`, 2)
	end
	local object = Mock.fn(original)
	local reset = object.mockRestore
	object.mockRestore = function(...)
		reset(...)
		target[key] = original
	end
	target[key] = object
	return object
end

local function each(name: string)
	for _, object in all do
		object[name]()
	end
end

function Mock.clearAllMocks()
	each("mockClear")
end

function Mock.resetAllMocks()
	each("mockReset")
end

function Mock.restoreAllMocks()
	each("mockRestore")
end

return Mock
