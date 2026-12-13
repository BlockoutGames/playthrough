--!strict
-- The fires client:fuzzServer makes, and the holdings it compares.
local Fuzz = require("../../../packages/runtime/src/Server/Fuzz")
local Playthrough = require("../../../packages/runtime/src")
local test, expect = Playthrough.test, Playthrough.expect

local function labels(cases: { Fuzz.Case }): { string }
	local list = {}
	for _, case in cases do
		table.insert(list, case.label)
	end
	return list
end

test("with no valid call, each hostile value goes alone, after a fire with no arguments", function()
	local values = Fuzz.values()
	local cases = Fuzz.cases(nil, values)
	expect(#cases).toBe(#values + 1)
	expect(cases[1].label).toBe("no arguments")
	expect(cases[1].args.n).toBe(0)
	expect(table.find(labels(cases), "NaN")).never.toBeNil()
	expect(cases[2].args.n).toBe(1) -- nil still counts as an argument
end)

test("with a valid call, each argument in turn takes each value, after a fire with none", function()
	local values = Fuzz.values()
	local cases = Fuzz.cases({ "sword", 1 } :: { any }, values)
	expect(#cases).toBe(1 + 2 * #values)
	local negative = cases[table.find(labels(cases), "argument 2 = -1") :: number]
	expect(negative.args[1]).toBe("sword")
	expect(negative.args[2]).toBe(-1)
	expect(negative.args.n).toBe(2)
end)

test("other players' instances join the hostile values, named by their path", function()
	local folder = Instance.new("Folder")
	folder.Name = "Bob"
	local values = Fuzz.values({ folder })
	expect(values[#values].label).toBe("Bob")
	expect(values[#values].value).toBe(folder)
end)

test("holdings read leaderstats and attributes, sorted, so any change shows", function()
	local player = Instance.new("Folder")
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player
	local coins: any = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = 100
	coins.Parent = stats
	player:SetAttribute("Level", 3)
	expect(Fuzz.holdings(player)).toBe("Coins = 100, Level = 3")
	coins.Value = 150
	expect(Fuzz.holdings(player)).toBe("Coins = 150, Level = 3")
end)
