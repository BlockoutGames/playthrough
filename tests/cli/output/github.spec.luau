--!strict
local Playthrough = require("../../../packages/runtime/src")
local github = require("../../../packages/cli/src/output/github")
local summary = require("../../../packages/cli/src/coverage/summary")
local terminal = require("../../../packages/cli/src/output/terminal")
local test, expect = Playthrough.test, Playthrough.expect

local RESULTS: { terminal.FileResult } = {
	{
		file = "e2e/Shop.e2e.luau",
		seconds = 2,
		logs = {},
		tests = {
			{ name = "opens", status = "passed", seconds = 1, steps = {}, logs = {} },
			{
				name = "buys: a, b",
				status = "failed",
				seconds = 1,
				line = 14,
				error = "expected 1 to be 2\n100% sure | really",
				steps = {},
				logs = {},
			},
		},
	},
	{ file = "e2e/Broken.e2e.luau", seconds = 0, tests = {}, logs = {}, error = "the spec failed to load" },
}

return Playthrough.spec(function()
	test("an annotation per failure, on the spec line, with GitHub's escapes", function()
		local lines = github.annotations(RESULTS)
		expect(#lines).toBe(2)
		expect(lines[1]).toBe(
			"::error file=e2e/Shop.e2e.luau,line=14,title=buys%3A a%2C b::expected 1 to be 2%0A100%25 sure | really"
		)
		expect(lines[2]).toContain("::error file=e2e/Broken.e2e.luau,title=Spec file did not run::")
	end)

	test("the job summary lists totals and each failure's first line", function()
		local markdown = github.summary(RESULTS, 3, "end-to-end")
		expect(markdown).toContain("### ❌ Playthrough: end-to-end")
		expect(markdown).toContain("**1** passed · **1** failed")
		expect(markdown).toContain("| `e2e/Shop.e2e.luau:14` | buys: a, b | expected 1 to be 2 |")
		expect(markdown).toContain("| `e2e/Broken.e2e.luau` | did not run | the spec failed to load |")
	end)

	test("coverage in the summary lists files below 100%, worst first", function()
		local result = summary.build(
			{ ["a.luau"] = { 1, 2 }, ["b.luau"] = { 1, 2, 3, 4 }, ["c.luau"] = { 1 } },
			{ ["a.luau"] = { [1] = 1 }, ["b.luau"] = { [1] = 1, [2] = 1, [3] = 1 }, ["c.luau"] = { [1] = 1 } }
		)
		local markdown = summary.markdown(result)
		expect(markdown).toContain("#### Coverage: 71.4% (5/7 lines)")
		local first = string.find(markdown, "a.luau", 1, true) :: number
		local second = string.find(markdown, "b.luau", 1, true) :: number
		expect(first < second).toBe(true)
		local complete = string.find(markdown, "c.luau", 1, true)
		expect(complete).toBeNil()
	end)
end)
