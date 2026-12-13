--!strict
-- Property-based tests: Playthrough.check runs a function on many generated inputs and, when one
-- fails, shrinks it to the smallest input that still fails. Pure Luau, so it runs at every level.
--
--   check({ gen.array(gen.integer(-100, 100)) }, function(list)
--       expect(#Inventory.sort(list)).toBe(#list)
--   end)

local Expect = require("./Assertions/Expect")
local Values = require("./Assertions/Values")

local Property = {}

export type Rng = { next: (self: Rng) -> number, int: (self: Rng, min: number, max: number) -> number }
-- `make` builds a value from the random source and a size (0 to 1, growing over the run);
-- `shrink` lists smaller values to try, most promising first.
export type Gen<T> = { make: (rng: Rng, size: number) -> T, shrink: (value: T) -> { T } }
export type CheckOptions = { runs: number?, seed: number? }

local MAX_SHRINKS = 500

-- A seeded random source (Park-Miller), the same in Lune and Roblox: every product stays below
-- 2^53, so each step is exact.
function Property.rng(seed: number): Rng
	local state = math.floor(seed) % 2147483646 + 1
	local self = {} :: any
	function self.next(_): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function self.int(this: Rng, min: number, max: number): number
		return math.min(max, min + math.floor(this:next() * (max - min + 1)))
	end
	return self
end

local gen = {}
Property.gen = gen

-- Whole numbers from `min` to `max` (default -1000 to 1000), shrinking toward 0 (or the nearest bound).
function gen.integer(min: number?, max: number?): Gen<number>
	local low, high = min or -1000, max or 1000
	assert(low <= high, "gen.integer: min must not be above max")
	local target = math.clamp(0, low, high)
	return {
		make = function(rng, size)
			local reach = math.max(1, math.floor((high - low) * size))
			return math.clamp(rng:int(target - reach, target + reach), low, high)
		end,
		shrink = function(value)
			if value == target then
				return {}
			end
			local list = { target }
			local half = target + math.floor((value - target) / 2)
			if half ~= target and half ~= value then
				table.insert(list, half)
			end
			table.insert(list, if value > target then value - 1 else value + 1)
			return list
		end,
	}
end

-- Numbers from `min` to `max` (default -1000 to 1000), shrinking toward 0 and whole numbers.
function gen.number(min: number?, max: number?): Gen<number>
	local low, high = min or -1000, max or 1000
	local target = math.clamp(0, low, high)
	return {
		make = function(rng, size)
			return math.clamp(target + (rng:next() * 2 - 1) * (high - low) * math.max(size, 0.01), low, high)
		end,
		shrink = function(value)
			if value == target then
				return {}
			end
			local list = { target }
			local whole = math.clamp(if value < 0 then math.ceil(value) else math.floor(value), low, high)
			if whole ~= value then
				table.insert(list, whole)
			end
			table.insert(list, target + (value - target) / 2)
			return list
		end,
	}
end

function gen.boolean(): Gen<boolean>
	return {
		make = function(rng)
			return rng:next() < 0.5
		end,
		shrink = function(value)
			return if value then { false } else {}
		end,
	}
end

-- One of the values given, shrinking toward the first.
function gen.oneOf<T>(...: T): Gen<T>
	local options = { ... }
	assert(#options > 0, "gen.oneOf needs at least one value")
	return {
		make = function(rng)
			return options[rng:int(1, #options)]
		end,
		shrink = function(value)
			local list = {}
			for _, option in options do
				if option == value then
					break
				end
				table.insert(list, option)
			end
			return list
		end,
	}
end

local function shrinkList<T>(list: { T }, each: (T) -> { T }): { { T } }
	local out: { { T } } = {}
	if #list == 0 then
		return out
	end
	table.insert(out, {})
	if #list > 1 then
		table.insert(out, table.move(list, 1, math.floor(#list / 2), 1, {}))
	end
	for index = 1, math.min(#list, 20) do
		local without = table.clone(list)
		table.remove(without, index)
		table.insert(out, without)
	end
	for index = 1, math.min(#list, 20) do
		local smaller = each(list[index])[1]
		if smaller ~= nil then
			local copy = table.clone(list)
			copy[index] = smaller
			table.insert(out, copy)
		end
	end
	return out
end

-- Arrays of `item` up to `maxLength` long (default 20), shrinking by length, then by item.
function gen.array<T>(item: Gen<T>, maxLength: number?): Gen<{ T }>
	local longest = maxLength or 20
	return {
		make = function(rng, size)
			local list = {}
			for _ = 1, rng:int(0, math.floor(longest * size + 0.5)) do
				table.insert(list, item.make(rng, size))
			end
			return list
		end,
		shrink = function(value)
			return shrinkList(value, item.shrink)
		end,
	}
end

local LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 _-!?"

-- Strings up to `maxLength` (default 20) of letters, digits, spaces and a little punctuation.
function gen.string(maxLength: number?): Gen<string>
	local chars = gen.array(gen.integer(1, #LETTERS), maxLength)
	local function text(codes: { number }): string
		local parts = {}
		for _, code in codes do
			table.insert(parts, string.sub(LETTERS, code, code))
		end
		return table.concat(parts)
	end
	local function codes(value: string): { number }
		local list = {}
		for index = 1, #value do
			table.insert(list, string.find(LETTERS, string.sub(value, index, index), 1, true) or 1)
		end
		return list
	end
	return {
		make = function(rng, size)
			return text(chars.make(rng, size))
		end,
		shrink = function(value)
			local list = {}
			for _, smaller in chars.shrink(codes(value)) do
				table.insert(list, text(smaller))
			end
			return list
		end,
	}
end

-- Tables with a value from each field's generator: gen.record({ name = gen.string(), level = gen.integer(1, 99) }).
function gen.record(fields: { [string]: Gen<any> }): Gen<{ [string]: any }>
	local keys = {}
	for key in fields do
		table.insert(keys, key)
	end
	table.sort(keys)
	return {
		make = function(rng, size)
			local value = {}
			for _, key in keys do
				value[key] = fields[key].make(rng, size)
			end
			return value
		end,
		shrink = function(value)
			local list = {}
			for _, key in keys do
				for _, smaller in fields[key].shrink(value[key]) do
					local copy = table.clone(value)
					copy[key] = smaller
					table.insert(list, copy)
				end
			end
			return list
		end,
	}
end

local function failure(fn: (...any) -> (), args: { any }): string?
	local ok, problem = pcall(function()
		fn(table.unpack(args, 1, #args))
	end)
	if ok then
		return nil
	end
	return if type(problem) == "table" and problem.message then problem.message else tostring(problem)
end

-- The smallest arguments that still fail, trying each argument's smaller values in turn.
function Property.shrink(
	gens: { Gen<any> },
	fn: (...any) -> (),
	args: { any },
	problem: string
): ({ any }, string, number)
	local steps = 0
	local improved = true
	while improved and steps < MAX_SHRINKS do
		improved = false
		for index, generator in gens do
			for _, smaller in generator.shrink(args[index]) do
				steps += 1
				local candidate = table.clone(args)
				candidate[index] = smaller
				local smallerProblem = failure(fn, candidate)
				if smallerProblem then
					args, problem, improved = candidate, smallerProblem, true
					break
				end
				if steps >= MAX_SHRINKS then
					break
				end
			end
			if improved then
				break
			end
		end
	end
	return args, problem, steps
end

-- Runs `fn` with values from `gens` `runs` times (default 100); on a failure, shrinks it and
-- fails with the smallest input, the seed to repeat it, and the failure's message.
function Property.check(gens: { Gen<any> }, fn: (...any) -> (), options: CheckOptions?)
	local runs = (options and options.runs) or 100
	local seed = (options and options.seed) or math.floor((os.clock() * 1e6 + os.time()) % 2147483647)
	local rng = Property.rng(seed)
	for run = 1, runs do
		local size = if runs > 1 then (run - 1) / (runs - 1) else 1
		local args = {}
		for index, generator in gens do
			args[index] = generator.make(rng, size)
		end
		local problem = failure(fn, args)
		if problem then
			local smallest, message = Property.shrink(gens, fn, args, problem)
			local shown = {}
			for index = 1, #gens do
				table.insert(shown, Values.format(smallest[index]))
			end
			Expect.fail(
				`property failed after {run} {if run == 1 then "case" else "cases"} (repeat it with seed = {seed}): smallest failing input: {table.concat(
					shown,
					", "
				)}\n{message}`
			)
		end
	end
end

return Property
