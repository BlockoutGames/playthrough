--!strict
local Playthrough = require("../../packages/runtime/src")
local Format = require("../../packages/plugin/src/Model/Format")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("seconds shows milliseconds under a second and tenths above", function()
		expect(Format.seconds(0.0123)).toBe("12ms")
		expect(Format.seconds(nil)).toBe("0ms")
		expect(Format.seconds(0.9996)).toBe("1000ms")
		expect(Format.seconds(1)).toBe("1.0s")
		expect(Format.seconds(12.34)).toBe("12.3s")
	end)

	test("plural", function()
		expect(Format.plural(1, "spec file")).toBe("1 spec file")
		expect(Format.plural(0, "test")).toBe("0 tests")
		expect(Format.plural(3, "test")).toBe("3 tests")
	end)

	test("mark gives each state its symbol and tone", function()
		expect({ Format.mark("passed") }).toEqual({ "✓", "good" })
		expect({ Format.mark("failed") }).toEqual({ "✗", "bad" })
		expect({ Format.mark("running") }).toEqual({ "…", "muted" })
		expect({ Format.mark("flaky") }).toEqual({ "○", "flaky" })
	end)

	test("summary lists the states present, in order, with the time", function()
		local text, tone = Format.summary({
			file = "x",
			seconds = 2.5,
			tests = {
				{ name = "a", status = "skipped" },
				{ name = "b", status = "failed" },
				{ name = "c", status = "passed" },
				{ name = "d", status = "passed" },
			},
		})
		expect(text).toBe("2 passed · 1 failed · 1 skipped in 2.5s")
		expect(tone).toBe("bad")
		expect({ Format.summary({ file = "x", seconds = 0.2, tests = { { name = "a", status = "passed" } } }) }).toEqual({
			"1 passed in 200ms",
			"good",
		})
	end)

	test("summary of a file that did not run says why", function()
		expect({ Format.summary({ file = "x", tests = {}, error = "Studio could not start the test" }) }).toEqual({
			"did not run: Studio could not start the test",
			"bad",
		})
	end)

	test("listing counts the tests, or shows why there are none", function()
		expect({ Format.listing({ tests = { { name = "a" } } }) }).toEqual({ "1 test", "muted" })
		expect({ Format.listing({ tests = {}, error = "the spec body failed" }) }).toEqual({
			"the spec body failed",
			"bad",
		})
	end)

	test("runEnded", function()
		expect({ Format.runEnded(0) }).toEqual({ "All passed.", "good" })
		local text, tone = Format.runEnded(2)
		expect(string.sub(text, 1, 9)).toBe("2 failed.")
		expect(tone).toBe("bad")
	end)

	test("coverage tone and heading", function()
		expect(Format.coverageTone(90)).toBe("good")
		expect(Format.coverageTone(89.9)).toBe("flaky")
		expect(Format.coverageTone(60)).toBe("flaky")
		expect(Format.coverageTone(59)).toBe("bad")
		expect(Format.coverageHeading({ files = {} })).toBe(
			"No coverage yet. Run playthrough run --coverage (or test --coverage) in the terminal, then refresh."
		)
		local heading = Format.coverageHeading({
			kind = "unit",
			percent = 87.25,
			files = { { file = "a", percent = 87.25, covered = 1, total = 1, missed = {} } },
		})
		expect(string.sub(heading, 1, 44)).toBe("87.2% of lines, from the unit run of the las")
	end)
end)
