--!strict
-- Which calls become tests: the fewest that keep what the others reach and catch.
local Playthrough = require("../../../../packages/runtime/src")
local minimise = require("../../../../packages/cli/src/generate/explore/minimise")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a mutant only a huge argument reaches is never run, so it is no survivor", function()
		local entry: any = {
			candidate = { member = "go", args = { 'string.rep("a", 10000)' }, seed = true },
			observation = { hits = { [1] = 1 } },
		}
		local kept, survivors = minimise.select({} :: any, "local x = 1 + 1\n", { entry })
		expect(kept).toEqual({ entry })
		expect(survivors).toEqual({})
	end)
end)
