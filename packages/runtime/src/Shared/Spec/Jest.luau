--!strict
-- Jest-Lua's globals on Playthrough's runner, so specs written for Jest-Lua run unchanged under
-- `playthrough test`: describe and it/test (with each, skip, only and todo), xit, fit, xdescribe
-- and fdescribe, the four hooks, expect with Jest's matchers and toMatchSnapshot, jest.fn /
-- jest.spyOn, and fake timers.
-- `playthrough test` hands this table to a spec that requires JestGlobals, and puts it in every
-- spec file's globals, as Jest-Lua's injectGlobals does.
--
-- shortcut: no module mocks or `done` callbacks; a spec that uses one fails with its name. Add
-- them when a real suite needs them.

local Expect = require("../Assertions/Expect")
local Mock = require("../Doubles/Mock")
local Spec = require("./Spec")
local Timers = require("../Doubles/Timers")
local Values = require("../Assertions/Values")

local test = Spec.test
local describe: any = test.describe

-- A row of an each table, as the arguments it gives: an array row is spread, anything else
-- (an object row, or a single value) is one argument.
local function argumentsOf(row: any): { any }
	if type(row) == "table" and (#row > 0 or next(row) == nil) then
		return row
	end
	return { row }
end

-- A name from an each template: %s %d %i %f %j %o %p take the next argument, %# the row's index,
-- %% a percent sign, and $key a field of an object row.
local function title(template: string, row: any, index: number): string
	local args = argumentsOf(row)
	local position = 0
	local text = string.gsub(template, "%%([sdifjop#%%])", function(kind: string): string
		if kind == "%" then
			return "%"
		elseif kind == "#" then
			return tostring(index - 1)
		end
		position += 1
		local value = args[position]
		if kind == "s" then
			return tostring(value)
		elseif kind == "d" or kind == "i" then
			local number = tonumber(value)
			return if number then tostring(if number >= 0 then math.floor(number) else math.ceil(number)) else "NaN"
		elseif kind == "f" then
			return tostring(tonumber(value))
		end
		return Values.format(value)
	end)
	if type(row) == "table" and #row == 0 then
		text = string.gsub(text, "%$([%w_]+)", function(key: string): string
			local value = row[key]
			if value == nil then
				return "$" .. key
			end
			return if type(value) == "string" then value else Values.format(value)
		end)
	end
	return text
end

-- Jest's third argument is a timeout in milliseconds.
local function registrar(flags: { skip: boolean?, only: boolean? })
	return function(name: string, fn: (...any) -> ()?, timeout: number?)
		local options: Spec.TestOptions = {
			skip = flags.skip,
			only = flags.only,
			numberDuplicates = true,
			timeout = if timeout then timeout / 1000 else nil,
		}
		test(name, options, function()
			if fn == nil then
				return
			end
			(fn :: () -> ())()
		end)
	end
end

local function eachOf(register: (string, (...any) -> ()?, number?) -> ())
	return function(rows: { any })
		assert(type(rows) == "table", "each(rows): rows must be a table")
		return function(template: string, fn: (...any) -> (), timeout: number?)
			for index, row in rows do
				local args = argumentsOf(row)
				register(title(template, row, index), function()
					fn(table.unpack(args))
				end, timeout)
			end
		end
	end
end

-- A function that is also a table, so `it.skip.each` and `describe.only.each` can hang off it.
local function callable(fn: (...any) -> ()): any
	return setmetatable({}, {
		__call = function(_, ...)
			fn(...)
		end,
	})
end

local function testFunction(): any
	local base, skip, only = registrar({}), registrar({ skip = true }), registrar({ only = true })
	local it = callable(base)
	it.skip = callable(skip)
	it.only = callable(only)
	it.todo = function(name: string)
		skip(name, nil)
	end
	it.each = eachOf(base)
	it.skip.each = eachOf(skip)
	it.only.each = eachOf(only)
	return it
end

local function describeFunction(): any
	local function each(group: (string, () -> ()) -> ())
		return function(rows: { any })
			return function(template: string, body: (...any) -> ())
				for index, row in rows do
					local args = argumentsOf(row)
					group(title(template, row, index), function()
						body(table.unpack(args))
					end)
				end
			end
		end
	end
	local block = callable(describe)
	block.skip = callable(describe.skip)
	block.only = callable(describe.only)
	block.each = each(describe)
	block.skip.each = each(describe.skip)
	block.only.each = each(describe.only)
	return block
end

-- Jest's hooks take no argument and an optional timeout, which the runner's own timeout covers.
local function hook(register: (fn: (context: any) -> ()) -> ())
	return function(fn: () -> ())
		register(function()
			fn()
		end)
	end
end

local jest = setmetatable({
	fn = Mock.fn,
	spyOn = Mock.spyOn,
	isMockFunction = Mock.isMock,
	clearAllMocks = Mock.clearAllMocks,
	resetAllMocks = Mock.resetAllMocks,
	restoreAllMocks = Mock.restoreAllMocks,
	-- Fake timers, in Jest's milliseconds; Timers counts in seconds.
	useFakeTimers = Timers.useFake,
	useRealTimers = Timers.useReal,
	advanceTimersByTime = function(ms: number)
		Timers.advance(ms / 1000)
	end,
	runAllTimers = Timers.runAll,
	runOnlyPendingTimers = Timers.runOnlyPending,
	getTimerCount = Timers.pending,
	setSystemTime = function(ms: number)
		Timers.setSystemTime(ms / 1000)
	end,
}, {
	__index = function(_, key)
		error(`jest.{tostring(key)} is not supported by playthrough test yet`, 2)
	end,
})

local it = testFunction()
local block = describeFunction()

local Jest = {
	describe = block,
	it = it,
	test = it,
	xit = it.skip,
	xtest = it.skip,
	fit = it.only,
	xdescribe = block.skip,
	fdescribe = block.only,
	expect = Expect.expect,
	beforeAll = hook(test.beforeAll),
	afterAll = hook(test.afterAll),
	beforeEach = hook(test.beforeEach),
	afterEach = hook(test.afterEach),
	jest = jest,
}

return Jest
