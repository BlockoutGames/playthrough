--!strict
local Playthrough = require("../../../packages/runtime/src")
local Protocol = require("../../../packages/runtime/src/Shared/Protocol")
local Trace = require("../../../packages/runtime/src/Shared/Trace")
local traceReport = require("../../../packages/cli/src/report/trace")
local test, expect = Playthrough.test, Playthrough.expect

local BUY = { { kind = "role", role = "button", name = "Buy" } }

return Playthrough.spec(function()
	test("commands read the way the test wrote them", function()
		expect(Trace.describe("action", { steps = BUY, action = "click", params = {} })).toBe(
			'getByRole("button", { name = "Buy" }).click()'
		)
		expect(Trace.describe("action", { steps = BUY, action = "fill", params = { text = "Sam" } })).toBe(
			'getByRole("button", { name = "Buy" }).fill({ text = "Sam" })'
		)
		expect(Trace.describe("assert", { steps = BUY, matcher = "toHaveText", args = { "Buy" }, negate = true })).toBe(
			'expect(getByRole("button", { name = "Buy" })).never.toHaveText("Buy")'
		)
		expect(Trace.describe("press", { key = "Shift+E" })).toBe('press("Shift+E")')
		expect(Trace.describe("fireServer", { remote = "Buy", args = table.pack("sword", 3) })).toBe(
			'fireServer("Buy", "sword", 3)'
		)
		expect(Trace.describe("call", { name = "cameraMode", params = { n = 0 } })).toBe('call "cameraMode"()')
		expect(Trace.describe("leave", {})).toBe("leave()")
	end)

	test("a long screen is cut and says how much was left out", function()
		expect(Trace.screen(nil)).toBeNil()
		expect(Trace.screen("short")).toBe("short")
		local cut = Trace.screen(string.rep("x", Trace.MAX_SCREEN + 5)) :: string
		expect(#cut < Trace.MAX_SCREEN + 40).toBe(true)
		expect(cut).toContain("5 more characters")
	end)

	test("the page lists each failed test's commands, escaped, with the failed one open", function()
		local entries: { Protocol.TraceEntry } = {
			{
				client = 1,
				command = "action",
				detail = 'getByText("<b>").click()',
				at = 0.1,
				seconds = 0.2,
				ok = true,
				screen = "- Frame",
			},
			{
				client = 1,
				command = "assert",
				detail = "expect(x)",
				at = 0.4,
				seconds = 5,
				ok = false,
				error = "got <nothing>",
			},
		}
		local results: { Protocol.FileResult } = {
			{
				file = "e2e/Shop.e2e.luau",
				logs = {},
				seconds = 1,
				tests = {
					{
						name = "buys",
						status = "failed",
						seconds = 1,
						steps = {},
						logs = {},
						line = 9,
						error = "boom",
						trace = entries,
						traceDropped = 4,
					},
					{ name = "opens", status = "passed", seconds = 1, steps = {}, logs = {} },
				},
			},
		}
		local page = traceReport.html(results) :: string
		expect(page).toContain("e2e/Shop.e2e.luau:9 › buys")
		expect(page).toContain("getByText(&quot;&lt;b&gt;&quot;).click()")
		expect(page).toContain('<details open><summary><span class="time">+0.40s</span>')
		expect(page).toContain("got &lt;nothing&gt;")
		expect(page).toContain("(no screen for this command)")
		expect(page).toContain("4 more commands not kept")
		expect(page).never.toContain("opens")
		expect(traceReport.html({ { file = "a", logs = {}, seconds = 0, tests = {} } })).toBeNil()
	end)
end)
