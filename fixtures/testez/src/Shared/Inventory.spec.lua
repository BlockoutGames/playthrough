--# selene: allow(undefined_variable)
-- A spec written for TestEZ, unchanged: it returns a function, in which describe, it, expect and
-- the hooks are globals. Its tests sit in a describe named after the file: "Inventory".
local Inventory = require(script.Parent.Inventory)

return function()
	local inventory

	beforeEach(function(context)
		inventory = Inventory.new(2)
		context.owner = "Builderman"
	end)

	afterEach(function()
		inventory = nil
	end)

	describe("add", function()
		beforeAll(function(context)
			context.item = "Sword"
		end)

		it("puts an item in", function(context)
			inventory:add(context.item)
			expect(inventory:count()).to.equal(1)
			expect(inventory:find("Sword")).to.be.ok()
			expect(inventory:find("Shield")).never.to.be.ok()
			expect(context.owner).to.equal("Builderman")
		end)

		it("refuses more than its capacity", function()
			inventory:add("Sword")
			inventory:add("Shield")
			expect(function()
				inventory:add("Bow")
			end).to.throw("inventory is full")
		end)
	end)

	describe("weight", function()
		it("is a tenth per item", function()
			inventory:add("Sword")
			expect(inventory:weight()).to.be.a("number")
			expect(inventory:weight()).to.be.near(0.1)
			expect(inventory:weight()).to.be.near(0.15, 0.1)
			expect(inventory).to.be.an("table")
		end)
	end)
end
