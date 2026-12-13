-- A module written for Roblox, tested by the TestEZ spec beside it.
local Inventory = {}
Inventory.__index = Inventory

function Inventory.new(capacity)
	return setmetatable({ capacity = capacity, items = {} }, Inventory)
end

function Inventory:add(name)
	if #self.items >= self.capacity then
		error("inventory is full")
	end
	table.insert(self.items, name)
end

function Inventory:count()
	return #self.items
end

function Inventory:find(name)
	return table.find(self.items, name)
end

function Inventory:weight()
	return #self.items * 0.1
end

return Inventory
