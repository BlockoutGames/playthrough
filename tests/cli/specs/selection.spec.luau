--!strict
local Playthrough = require("../../../packages/runtime/src")
local instances = require("../../../packages/cli/src/unit/instances")
local selection = require("../../../packages/cli/src/specs/selection")
local unit = require("../../../packages/cli/src/unit/run")
local test, expect = Playthrough.test, Playthrough.expect

local SPECS: any = {
	{ file = "tests/a.spec.luau", path = {} },
	{ file = "tests/b.spec.luau", path = {} },
	{ file = "tests/c.spec.luau", path = {} },
}

local function run(statuses: { [string]: { string } }, broken: string?): any
	local results = {}
	for file, list in statuses do
		local tests = {}
		for index, status in list do
			table.insert(tests, { name = `t{index}`, status = status, seconds = 0, steps = {}, logs = {} })
		end
		table.insert(results, { file = file, tests = tests, logs = {}, seconds = 0 })
	end
	if broken then
		table.insert(results, { file = broken, tests = {}, logs = {}, seconds = 0, error = "did not load" })
	end
	return { version = 1, kind = "unit", startedAt = 0, seconds = 0, shards = 1, results = results }
end

return Playthrough.spec({}, function()
	test("--test names one test in every file", function()
		local chosen = selection.choose(SPECS, "shop › buys", false, nil)
		expect(#chosen.specs).toBe(3)
		expect((chosen.names :: any)["tests/b.spec.luau"]).toEqual({ "shop › buys" })
	end)

	test("--last-failed keeps the files with failures and names their failed tests", function()
		local last =
			run({ ["tests/a.spec.luau"] = { "passed", "failed", "failed" }, ["tests/b.spec.luau"] = { "passed" } })
		local chosen = selection.choose(SPECS, nil, true, last)
		expect(#chosen.specs).toBe(1)
		expect(chosen.specs[1].file).toBe("tests/a.spec.luau")
		expect((chosen.names :: any)["tests/a.spec.luau"]).toEqual({ "t2", "t3" })
	end)

	test("a file that did not load reruns whole", function()
		local chosen = selection.choose(SPECS, nil, true, run({}, "tests/c.spec.luau"))
		expect(#chosen.specs).toBe(1)
		expect((chosen.names :: any)["tests/c.spec.luau"]).toBeNil()
	end)

	test("nothing to rerun says why, and the two flags refuse each other", function()
		expect(selection.choose(SPECS, nil, true, nil).empty).toContain("no earlier run")
		expect(selection.choose(SPECS, nil, true, run({ ["tests/a.spec.luau"] = { "passed" } })).empty).toContain(
			"no test failed"
		)
		expect(function()
			selection.choose(SPECS, "x", true, nil)
		end).toThrow("cannot be used together")
	end)

	test("list gives each test's full name, line and skip without running it", function()
		local listed = unit.list({ { file = "fixtures/listing.spec.luau", path = {} } } :: any, {
			runtime = "packages/runtime/src",
		})
		expect(listed[1].error).toBeNil()
		expect(listed[1].tests).toEqual({
			{ name = "first", line = 6, skip = false },
			{ name = "group › second", line = 10, skip = true },
		})
	end)

	test("a lenient tree gives an empty child where WaitForChild finds none", function()
		local tree = instances.new({ name = "Game", className = "DataModel", children = {} }, true)
		local folder = tree.game:GetService("Workspace"):WaitForChild("Built")
		expect(folder.Name).toBe("Built")
		expect(folder:WaitForChild("Deeper").Parent).toBe(folder)
		local strict = instances.new({ name = "Game", className = "DataModel", children = {} })
		expect(function()
			strict.game:GetService("Workspace"):WaitForChild("Built")
		end).toThrow("is not a child")
	end)
end)
