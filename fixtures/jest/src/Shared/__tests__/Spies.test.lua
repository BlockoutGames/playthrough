--# selene: allow(undefined_variable)
-- Jest-Lua's injected globals: no require of JestGlobals at all.
local Price = require(script.Parent.Parent.Price)

describe("spies", function()
	afterEach(function()
		jest.restoreAllMocks()
	end)

	test("spyOn records calls and keeps the original", function()
		local spy = jest.spyOn(Price, "double")
		expect(Price.double(3)).toBe(6)
		expect(spy).toHaveBeenCalledWith(3)
		spy.mockRestore()
		expect(jest.isMockFunction(Price.double)).toBe(false)
	end)

	describe.each({ { name = "small", amount = 1 }, { name = "large", amount = 1000 } })("a $name amount", function(row)
		it("doubles", function()
			expect(Price.double(row.amount)).toBe(row.amount * 2)
		end)
	end)
end)
