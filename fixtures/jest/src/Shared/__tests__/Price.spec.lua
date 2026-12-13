-- A spec written for Jest-Lua, unchanged: JestGlobals and the module under test are required by
-- instance, and the file returns nothing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest
local beforeEach = JestGlobals.beforeEach

local Price = require(script.Parent.Parent.Price)

describe("Price", function()
	local rate

	beforeEach(function()
		rate = 0.2
	end)

	it("adds tax", function()
		expect(Price.withTax(100, rate)).toBe(120)
	end)

	it.each({ { 1, 2 }, { 2, 4 } })("doubles %d to %d", function(amount, doubled)
		expect(Price.double(amount)).toBe(doubled)
	end)

	it("formats with a callback", function()
		local symbol, symbolFn = jest.fn()
		symbol.mockReturnValue("$")
		expect(Price.format(5, symbolFn)).toBe("$5")
		expect(symbol).toHaveBeenCalledWith(5)
		expect(symbol).toHaveBeenCalledTimes(1)
	end)

	it("matches objects", function()
		expect(Price.quote(10)).toMatchObject({ total = 10 })
		expect(Price.quote(10)).toEqual({ total = 10, currency = expect.any("string") })
		expect(Price.quote(10)).never.toHaveProperty("discount")
	end)

	it.todo("refunds")

	it("adds tax", function()
		expect(Price.withTax(10, 0)).toBe(10)
	end)
end)
