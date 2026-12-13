--!strict
local Playthrough = require("../../packages/runtime/src")
local Runner = require("../../packages/runtime/src/Shared/Runner")
local Spec = require("../../packages/runtime/src/Shared/Spec")
local task = require("@lune/task")
local test, expect = Playthrough.test, Playthrough.expect

local scheduler: Runner.Scheduler = {
	spawn = function(fn)
		return task.spawn(fn)
	end,
	cancel = function(thread)
		task.cancel(thread)
	end,
	step = function()
		task.wait()
	end,
	clock = os.clock,
}

-- Collects a body and runs it with `context`, returning the results by test name.
local function run(body: () -> (), context: any?): { [string]: any }
	local results = Runner.run(
		Spec.collect(Spec.define(body)),
		{ scheduler = scheduler, context = context, chunkName = "tests/runtime/Fixtures.spec.luau" }
	)
	local byName = {}
	for _, result in results do
		byName[result.name] = result
	end
	return byName
end

return Playthrough.spec(function()
	test("a test reads its fixtures, set up when first read and torn down after it", function()
		local calls = {}
		local results = run(function()
			local shopTest = Spec.test.extend({
				shop = function(use)
					table.insert(calls, "shop up")
					use({ stock = 3 })
					table.insert(calls, "shop down")
				end,
				unused = function(use)
					table.insert(calls, "unused up")
					use(true)
				end,
			})
			shopTest("buys", function(context)
				table.insert(calls, `test sees {context.shop.stock}`)
				table.insert(calls, `same value: {context.shop == context.shop}`)
			end)
		end)
		expect(results["buys"].status).toBe("passed")
		expect(calls).toEqual({ "shop up", "test sees 3", "same value: true", "shop down" })
	end)

	test("teardown runs when the test fails, and a fixture's dependencies come down after it", function()
		local calls = {}
		local results = run(function()
			local shopTest = Spec.test.extend({
				coins = function(use)
					use(100)
					table.insert(calls, "coins down")
				end,
				shop = function(use, context)
					-- Setting up may wait, as a session's commands do.
					task.wait()
					use({ coins = context.coins })
					table.insert(calls, "shop down")
				end,
			})
			shopTest("fails", function(context)
				expect(context.shop.coins).toBe(100)
				error("broke")
			end)
		end)
		expect(results["fails"].status).toBe("failed")
		expect(results["fails"].error).toContain("broke")
		expect(results["fails"].line).toBe(75) -- the error("broke") line, through the restart
		expect(calls).toEqual({ "shop down", "coins down" })
	end)

	test("a read of a fixture that waits to set up starts the test over once it is ready", function()
		local starts, setups = 0, 0
		local results = run(function()
			local slow = Spec.test.extend({
				player = function(use)
					setups += 1
					task.wait()
					use("alice")
				end,
			})
			slow("reads first", function(context)
				starts += 1
				expect(context.player).toBe("alice")
			end)
		end)
		expect(results["reads first"].status).toBe("passed")
		expect(starts).toBe(2)
		expect(setups).toBe(1)
	end)

	test("fixtures that read each other, or read one after use, are named", function()
		local results = run(function()
			local tangled = Spec.test.extend({
				left = function(use, context)
					task.wait()
					use(context.right)
				end,
				right = function(use, context)
					task.wait()
					use(context.left)
				end,
				late = function(use, context)
					use(1)
					local _ = context.left
				end,
			})
			tangled("cycle", function(context)
				local _ = context.left
			end)
			tangled("late", function(context)
				local _ = context.late
			end)
		end)
		expect(results["cycle"].error).toContain('fixtures "right" and "left" read each other')
		expect(results["late"].error).toContain('fixture "late" read "left" after use(value)')
	end)

	test("extend chains, and the context shows through with its methods", function()
		local session = {
			name = "session",
			greet = function(self: any, who: string): string
				return `{self.name} greets {who}`
			end,
		}
		local seen = {}
		local results = run(function()
			local base = Spec.test.extend({
				player = function(use)
					use("alice")
				end,
			})
			local extended = base.extend({
				greeting = function(use, context)
					use(context:greet(context.player))
				end,
			})
			extended.beforeEach(function(context)
				table.insert(seen, `hook sees {context.player}`)
			end)
			extended.describe("block", function()
				extended("greets", function(context)
					table.insert(seen, context.greeting)
				end)
				extended.skip("skipped", function() end)
			end)
		end, session)
		expect(results["block › greets"].status).toBe("passed")
		expect(results["block › skipped"].status).toBe("skipped")
		expect(seen).toEqual({ "hook sees alice", "session greets alice" })
	end)

	test("a fixture that fails names itself, in setup and in teardown", function()
		local results = run(function()
			local broken = Spec.test.extend({
				shop = function()
					error("no stock table")
				end,
				lazy = function() end,
				leaky = function(use)
					use(1)
					error("could not close")
				end,
				loop = function(use, context)
					use(context.loop)
				end,
			})
			broken("setup", function(context)
				local _ = context.shop
			end)
			broken("no use", function(context)
				local _ = context.lazy
			end)
			broken("teardown", function(context)
				local _ = context.leaky
			end)
			broken("cycle", function(context)
				local _ = context.loop
			end)
		end)
		expect(results["setup"].error).toContain('fixture "shop" failed: ')
		expect(results["setup"].error).toContain("no stock table")
		expect(results["no use"].error).toContain('fixture "lazy" failed: it returned without calling use(value)')
		expect(results["teardown"].error).toContain('fixture "leaky" failed in its teardown: ')
		expect(results["cycle"].error).toContain('fixture "loop" depends on itself')
	end)

	test("extend refuses what is not a table of functions", function()
		expect(function()
			Spec.test.extend({ shop = 3 } :: any)
		end).toThrow("fixtures is a table of name = function(use, context)")
	end)
end)
