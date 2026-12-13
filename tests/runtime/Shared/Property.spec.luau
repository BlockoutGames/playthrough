--!strict
-- Playthrough.check: generated inputs, and a failing one shrunk to the smallest that still fails.
local Playthrough = require("../../../packages/runtime/src")
local Property = require("../../../packages/runtime/src/Shared/Property")
local test, expect, check, gen = Playthrough.test, Playthrough.expect, Playthrough.check, Playthrough.gen

local function failureOf(fn: () -> ()): string
	local ok, problem: any = pcall(function()
		fn()
	end)
	assert(not ok, "expected a failure")
	return if type(problem) == "table" and (problem :: any).message then (problem :: any).message else tostring(problem)
end

test("a property that holds passes every run", function()
	check({ gen.integer(), gen.integer() }, function(a, b)
		expect(a + b).toBe(b + a)
	end)
end)

test("a failing number shrinks to the smallest that fails", function()
	local message = failureOf(function()
		check({ gen.integer(-1000, 1000) }, function(n)
			expect(n).toBeLessThan(10)
		end, { seed = 7 })
	end)
	expect(message).toContain("smallest failing input: 10\n")
	expect(message).toContain("repeat it with seed = 7")
end)

test("a failing list shrinks to one item, itself shrunk", function()
	local message = failureOf(function()
		check({ gen.array(gen.integer(0, 100)) }, function(list)
			for _, n in list do
				expect(n).toBeLessThan(50)
			end
		end, { seed = 3 })
	end)
	expect(message).toContain("smallest failing input: { 50 }")
end)

test("the same seed makes the same inputs", function()
	local function inputs(seed: number): { any }
		local seen = {}
		check({ gen.record({ name = gen.string(8), level = gen.integer(1, 99), on = gen.boolean() }) }, function(value)
			table.insert(seen, value)
		end, { runs = 20, seed = seed })
		return seen
	end
	expect(inputs(11)).toEqual(inputs(11))
	expect(inputs(11)).never.toEqual(inputs(12))
end)

test("every generator keeps to its bounds", function()
	local rng = Property.rng(5)
	for _ = 1, 200 do
		local n = gen.integer(3, 9).make(rng, 1)
		expect(n >= 3 and n <= 9 and n % 1 == 0).toBe(true)
		local x = gen.number(-2, 2).make(rng, 1)
		expect(x >= -2 and x <= 2).toBe(true)
		expect(#gen.string(5).make(rng, 1) <= 5).toBe(true)
		expect(#gen.array(gen.boolean(), 4).make(rng, 1) <= 4).toBe(true)
		expect(table.find({ "a", "b" }, gen.oneOf("a", "b").make(rng, 1))).never.toBeNil()
	end
end)
