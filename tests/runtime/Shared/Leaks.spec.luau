--!strict
-- The instance counts session:expectNoLeaks compares.
local Leaks = require("../../../packages/runtime/src/Shared/Leaks")
local Playthrough = require("../../../packages/runtime/src")
local test, expect = Playthrough.test, Playthrough.expect

local function tree(): (Instance, Instance)
	local root = Instance.new("Folder")
	root.Name = "Game"
	local effects = Instance.new("Folder")
	effects.Name = "Effects"
	effects.Parent = root
	return root, effects
end

test("a census counts instances by parent and class, below the root's children", function()
	local root, effects = tree()
	Instance.new("Part").Parent = effects
	Instance.new("Part").Parent = effects
	local census = Leaks.census(root)
	expect(census["Game.Effects › Part"]).toBe(2)
	expect(census["Game › Folder"]).toBeNil() -- the root's children are where counting starts
end)

test("compare gives the net growth and the groups that grew, largest first", function()
	local root, effects = tree()
	local before = Leaks.census(root)
	for _ = 1, 3 do
		Instance.new("Part").Parent = effects
	end
	Instance.new("Sound").Parent = effects
	local growth = Leaks.compare(before, Leaks.census(root))
	expect(growth.total).toBe(4)
	expect(growth.grew[1]).toEqual({ group = "Game.Effects › Part", by = 3 })
	expect(growth.grew[2]).toEqual({ group = "Game.Effects › Sound", by = 1 })
end)

test("instances that went away count against the growth", function()
	local root, effects = tree()
	local part = Instance.new("Part")
	part.Parent = effects
	local before = Leaks.census(root)
	part:Destroy()
	Instance.new("Sound").Parent = effects
	local growth = Leaks.compare(before, Leaks.census(root))
	expect(growth.total).toBe(0)
end)
