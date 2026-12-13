--!strict
-- toMatchScreenSnapshot and toBeAccessible from the server's side: a stand-in owner answers as the
-- client would (Client/Query/Matchers.luau), with the outline of a Lune Instance tree.
local Locator = require("../../../../packages/runtime/src/Shared/Locator")
local Playthrough = require("../../../../packages/runtime/src")
local Runner = require("../../../../packages/runtime/src/Shared/Spec/Runner")
local Snapshot = require("../../../../packages/runtime/src/Client/Query/Snapshot")
local Snapshots = require("../../../../packages/runtime/src/Shared/Assertions/Snapshots")
local Spec = require("../../../../packages/runtime/src/Shared/Spec/Spec")
local gui = require("../../Client/Query/gui")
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

type Screen = { current: Instance?, sent: { { name: string, args: any, timeout: number? } } }

-- An owner whose client shows `screen.current`, and remembers what it was sent.
local function client(screen: Screen): any
	local owner = {}
	function owner._actionTimeout()
		return 0.05
	end
	function owner._send(_, name: string, args: any, timeout: number?): any
		table.insert(screen.sent, { name = name, args = args, timeout = timeout })
		if name == "screenSnapshot" then
			if not screen.current then
				return {
					pass = false,
					message = `expect({Locator.describe(args.steps)}).toMatchScreenSnapshot(): got no element matches after {args.timeout}s`,
				}
			end
			local outline = Snapshot.outline(screen.current :: Instance, true)
			return { pass = args.args[1] == nil or outline == args.args[1], value = outline }
		end
		return { pass = true }
	end
	return Locator.new(owner, { { kind = "testId", id = "shop" } })
end

local function shop(coins: number): Instance
	return gui("Frame", { Name = "Shop" }, {
		gui("TextLabel", { Name = "Coins", Text = `Coins: {coins}` }),
		gui("TextButton", { Name = "Buy", Text = "Buy" }),
	})
end

-- Runs one test that calls `body` with a locator on `screen`: its result and what the snapshot
-- file should hold.
local function run(screen: Screen, body: (any) -> (), snapshots: Snapshots.Options?): (any, { [string]: string }?)
	local results, checked = Runner.run(
		Spec.collect(Spec.define(function()
			Spec.test("shows the shop", function()
				body(client(screen))
			end)
		end)),
		{ scheduler = scheduler, snapshots = snapshots }
	)
	return results[1], checked
end

-- Siblings by name: Buy before Coins.
local OUTLINE = '- TextButton "Buy" #Buy\n- TextLabel "Coins: 120" #Coins'

return Playthrough.spec(function()
	test("the first run keeps the outline as it is, and the next run matches it", function()
		local screen: Screen = { current = shop(120), sent = {} }
		local result, checked = run(screen, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end, { saved = {} })
		expect(result.status).toBe("passed")
		expect(checked).toEqual({ ["shows the shop 1"] = OUTLINE })
		expect(screen.sent[1].args.args).toEqual({})

		local again = run(screen, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end, { saved = checked })
		expect(again.status).toBe("passed")
		-- The client was given the saved outline to wait for.
		expect(screen.sent[2].args.args).toEqual({ OUTLINE })
	end)

	test("a changed screen fails with a line diff and keeps the saved outline", function()
		local screen: Screen = { current = shop(80), sent = {} }
		local result, checked = run(screen, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end, { saved = { ["shows the shop 1"] = OUTLINE } })
		expect(result.status).toBe("failed")
		expect(result.error).toBe(table.concat({
			'expect(getByTestId("shop")).toMatchScreenSnapshot(): snapshot "shows the shop 1" does not match (- snapshot, + received):',
			'  - TextButton "Buy" #Buy',
			'- - TextLabel "Coins: 120" #Coins',
			'+ - TextLabel "Coins: 80" #Coins',
			"Run with --update-snapshots to accept the new value.",
		}, "\n"))
		expect(checked).toEqual({ ["shows the shop 1"] = OUTLINE })
	end)

	test("--update-snapshots takes the new outline; CI will not write a missing one", function()
		local screen: Screen = { current = shop(80), sent = {} }
		local updated, rewritten = run(screen, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot("after buying", { timeout = 2 })
		end, { saved = { ["shows the shop: after buying 1"] = OUTLINE }, update = true })
		expect(updated.status).toBe("passed")
		expect((rewritten :: any)["shows the shop: after buying 1"]).toContain("Coins: 80")
		expect(screen.sent[1].args.args).toEqual({})
		expect(screen.sent[1].timeout).toBe(2)

		local ci = run(screen, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end, { saved = {}, ci = true })
		expect(ci.error).toContain("CI does not write them")
	end)

	test("no element, no snapshot file and never say what is wrong", function()
		local missing = run({ current = nil, sent = {} }, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end, { saved = {} })
		expect(missing.error).toBe(
			'expect(getByTestId("shop")).toMatchScreenSnapshot(): got no element matches after 0.05s'
		)

		local noFile = run({ current = shop(1), sent = {} }, function(shopLocator)
			expect(shopLocator).toMatchScreenSnapshot()
		end)
		expect(noFile.error).toContain("needs the spec's snapshot file")

		local negated = run({ current = shop(1), sent = {} }, function(shopLocator)
			expect(shopLocator).never.toMatchScreenSnapshot()
		end, { saved = {} })
		expect(negated.error).toContain("toMatchScreenSnapshot cannot be negated")
	end)

	test("expect.soft records a mismatch and the test goes on", function()
		local reached = false
		local result = run({ current = shop(80), sent = {} }, function(shopLocator)
			expect.soft(shopLocator).toMatchScreenSnapshot()
			reached = true
		end, { saved = { ["shows the shop 1"] = OUTLINE } })
		expect(reached).toBe(true)
		expect(result.status).toBe("failed")
		expect(result.error).toContain('+ - TextLabel "Coins: 80" #Coins')
	end)

	test("toBeAccessible sends its options to the client and takes the timeout out of them", function()
		local screen: Screen = { current = nil, sent = {} }
		local shopLocator = client(screen)
		expect(shopLocator).toBeAccessible({ minTextSize = 10, timeout = 2 })
		expect(shopLocator).toBeAccessible({ timeout = 3 })
		expect(shopLocator).never.toBeAccessible()
		expect(screen.sent[1].name).toBe("assert")
		expect(screen.sent[1].args).toEqual({
			steps = { { kind = "testId", id = "shop" } },
			matcher = "toBeAccessible",
			args = { { minTextSize = 10 } },
			negate = false,
			timeout = 2,
		})
		expect(screen.sent[2].args.args).toEqual({})
		expect(screen.sent[2].timeout).toBe(3)
		expect(screen.sent[3].args.negate).toBe(true)
	end)
end)
