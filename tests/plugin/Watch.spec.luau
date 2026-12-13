--!strict
local Playthrough = require("../../packages/runtime/src")
local Watch = require("../../packages/plugin/src/Model/Watch")
local test, expect = Playthrough.test, Playthrough.expect

local shop = { file = "e2e/Shop.e2e.luau", path = { "Shop" } }
local saves = { file = "e2e/Saves.e2e.luau", path = { "Saves" } }
local specs = { shop, saves }

return Playthrough.spec(function()
	test("nothing new, or an older version, plans nothing", function()
		expect(Watch.plan(4, { version = 4, files = {} }, specs)).toBe(nil)
		expect(Watch.plan(4, { version = 2, files = { shop.file } }, specs)).toBe(nil)
	end)

	test("a saved spec reruns just that spec", function()
		expect(Watch.plan(1, { version = 2, files = { saves.file } }, specs)).toEqual({
			touched = { saves },
			codeChanged = false,
			relist = false,
		})
	end)

	test("a change to the game's code reruns everything", function()
		local plan = Watch.plan(1, { version = 2, files = { "src/Shop.server.lua", shop.file } }, specs)
		expect(plan and plan.codeChanged).toBe(true)
		expect(plan and plan.touched).toEqual({ shop })
	end)

	test("a new spec file lists the specs again", function()
		local plan = Watch.plan(1, { version = 2, files = { "e2e/Menu.e2e.luau" } }, specs)
		expect(plan and plan.relist).toBe(true)
		expect(plan and plan.codeChanged).toBe(true)
	end)

	test("a file that is not code changes nothing to run", function()
		expect(Watch.plan(1, { version = 2, files = { "README.md" } }, specs)).toEqual({
			touched = {},
			codeChanged = false,
			relist = false,
		})
	end)
end)
