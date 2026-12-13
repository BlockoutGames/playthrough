--# selene: allow(undefined_variable)
-- TestEZ's expectation chain: never, throw, custom matchers from expect.extend, and calls with :
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Requiring TestEZ itself gets Playthrough's adapter; vendor/TestEZ.lua is never loaded.
local TestEZ = require(ReplicatedStorage.DevPackages.TestEZ)

return function()
	beforeAll(function()
		expect.extend({
			divisibleBy = function(received, divisor)
				local pass = received % divisor == 0
				local message = pass and ("Expected %d not to be divisible by %d"):format(received, divisor)
					or ("Expected %d to be divisible by %d"):format(received, divisor)
				return { pass = pass, message = message }
			end,
		})
	end)

	it("takes custom matchers from expect.extend", function()
		expect(10).to.be.divisibleBy(5)
		expect(10).never.to.be.divisibleBy(3)
	end)

	it("throws, with or without a message", function()
		expect(function()
			error("out of coins")
		end).to.throw()
		expect(function()
			error("out of coins")
		end).to.throw("out of coins")
		expect(function() end).never.to.throw()
		expect(function()
			error("out of gems")
		end).never.to.throw("coins")
	end)

	it("resets never after each check", function()
		expect(5).never.to.equal(6).to.equal(5)
		expect(nil).never.to.be.ok()
		expect(false).to.be.ok()
		expect("5").never.to.be.a("number")
		expect(1).never.to.be.near(2)
	end)

	it("takes : as well as .", function()
		expect(1):equal(1)
		expect("a").to:a("string")
	end)

	it("finds TestEZ's stand-in", function()
		expect(TestEZ.expect).to.equal(expect)
	end)
end
