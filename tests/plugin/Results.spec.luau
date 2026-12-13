--!strict
local Playthrough = require("../../packages/runtime/src")
local Results = require("../../packages/plugin/src/Model/Results")
local test, expect = Playthrough.test, Playthrough.expect

local shop = { file = "e2e/Shop.e2e.luau", path = { "Shop" } }
local saves = { file = "e2e/Saves.e2e.luau", path = { "Saves" } }
local menu = { file = "e2e/Menu.e2e.luau", path = { "Menu" } }

local function result(file: string, statuses: { [string]: string }, error: string?): any
	local tests = {}
	for name, status in statuses do
		table.insert(tests, { name = name, status = status })
	end
	table.sort(tests, function(a, b)
		return a.name < b.name
	end)
	return { file = file, tests = tests, seconds = 1, error = error }
end

return Playthrough.spec(function()
	test("a retried pass is flaky; other tests keep their status", function()
		expect(Results.state({ name = "a", status = "passed", flaky = true })).toBe("flaky")
		expect(Results.state({ name = "a", status = "failed" })).toBe("failed")
	end)

	test("failures counts failed tests, and a file that did not run as one", function()
		expect(Results.failures(result("x", { a = "failed", b = "passed", c = "failed" }))).toBe(2)
		expect(Results.failures(result("x", {}, "the spec failed to load"))).toBe(1)
		expect(Results.failures(result("x", { a = "passed", b = "skipped" }))).toBe(0)
	end)

	test("counts tallies each state, flaky apart from passed", function()
		local counts = Results.counts({
			file = "x",
			tests = {
				{ name = "a", status = "passed" },
				{ name = "b", status = "passed", flaky = true },
				{ name = "c", status = "skipped" },
			},
		})
		expect(counts).toEqual({ passed = 1, failed = 0, skipped = 1, flaky = 1 })
	end)

	test("Rerun failed takes the failed tests by name and whole files that did not run", function()
		local chosen, names = Results.failed({ shop, saves, menu }, {
			[shop.file] = result(shop.file, { buys = "failed", sells = "passed" }),
			[saves.file] = result(saves.file, {}, "Studio could not start the test"),
			-- menu never ran: nothing to rerun
		})
		expect(chosen).toEqual({ shop, saves })
		expect(names).toEqual({ [shop.file] = { "buys" } })
	end)

	test("Rerun failed finds nothing when everything passed", function()
		local chosen, names = Results.failed({ shop }, { [shop.file] = result(shop.file, { buys = "passed" }) })
		expect(#chosen).toBe(0)
		expect(next(names) == nil).toBe(true)
	end)

	test("failureText joins the error and every log line", function()
		expect(Results.failureText({
			name = "a",
			status = "failed",
			error = "ServerScriptService.Shop:31: boom",
			logs = { { message = "ReplicatedStorage.Price:7" }, { message = "warned" } },
		})).toBe("ServerScriptService.Shop:31: boom\nReplicatedStorage.Price:7\nwarned")
		expect(Results.failureText({ name = "a", status = "failed" })).toBe("")
	end)
end)
