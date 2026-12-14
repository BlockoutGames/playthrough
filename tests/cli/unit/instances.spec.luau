--!strict
-- The project's tree for unit specs (packages/cli/src/unit/instances.luau): Lune's WaitForChild,
-- and why a project gives no tree.
local Playthrough = require("../../../packages/runtime/src")
local instances = require("../../../packages/cli/src/unit/instances")
local test, expect = Playthrough.test, Playthrough.expect

local EMPTY = { name = "Game", className = "DataModel", children = {} }

return Playthrough.spec(function()
	test("WaitForChild finds a child, makes an empty one in a lenient tree, and errors in a strict one", function()
		local lenient = instances.new(EMPTY, true).game:GetService("Workspace")
		local built = instances.waitForChild(lenient, "Built")
		expect(built.Parent).toBe(lenient)
		expect(instances.waitForChild(lenient, "Built")).toBe(built)
		expect(instances.waitForChild(built, "Deeper").Parent).toBe(built)
		local strict = instances.new(EMPTY).game:GetService("Workspace")
		expect(function()
			instances.waitForChild(strict, "Built")
		end).toThrow("WaitForChild: Built is not a child of Workspace")
		expect(function()
			strict:WaitForChild("Built") -- the method Lune's instances get
		end).toThrow("is not a child")
	end)

	test("a project gives no tree without its file or its builder, and says why", function()
		expect({ instances.fromProject("fixtures/nowhere.project.json", "rojo") }).toEqual({
			nil :: any,
			"there is no project file at fixtures/nowhere.project.json",
		})
		local tree, problem = instances.fromProject("fixtures/world/default.project.json", "no-such-builder")
		expect(tree).toBeNil()
		expect(problem).toMatch("could not run no%-such%-builder")
	end)
end)
