--!strict
local Playthrough = require("../../../packages/runtime/src")
local boot = require("../../../packages/cli/src/studio/boot")
local fs = require("@lune/fs")
local common = require("../../../packages/cli/src/levels/common")
local config = require("../../../packages/cli/src/config/config")
local discover = require("../../../packages/cli/src/specs/discover")
local integration = require("../../../packages/cli/src/levels/integration")
local test, expect = Playthrough.test, Playthrough.expect

local function specs(count: number): { any }
	local list = {}
	for index = 1, count do
		table.insert(list, { file = `integration/F{index}.spec.luau`, path = { "integration", `F{index}.spec` } })
	end
	return list
end

local function result(file: string, status: string): any
	return {
		file = file,
		tests = { { name = "t", status = status, seconds = 0, steps = {}, logs = {} } },
		logs = {},
		seconds = 1,
	}
end

return Playthrough.spec(function()
	test("files are split into one session per worker, in order; isolated, one per file", function()
		local batches = integration.batches(specs(5), 2, false)
		expect(#batches).toBe(2)
		expect(#batches[1]).toBe(3)
		expect(batches[2][1].file).toBe("integration/F4.spec.luau")
		expect(#integration.batches(specs(2), 4, false)).toBe(2)
		expect(#integration.batches(specs(3), 1, true)).toBe(3)
	end)

	test("a finished session gives each file its result, attempts combined", function()
		local batch = specs(3)
		local outcome = integration.read(batch, {
			result(batch[1].file, "passed"),
			result(batch[2].file, "failed"),
			result(batch[2].file, "passed"),
			{ done = true, ran = 2, coverage = { ["src/A.luau"] = "1:1" } },
		}, "unused")
		-- The third file never started: the session stopped at maxFailures.
		expect(#outcome.results).toBe(2)
		expect(outcome.results[2].attempts).toBe(2)
		expect(outcome.results[2].tests[1].flaky).toBe(true)
		expect(#outcome.left).toBe(0)
		expect(outcome.coverage).toEqual({ ["src/A.luau"] = "1:1" })
	end)

	test("a session that died keeps what it printed, fails the file it was on and leaves the rest", function()
		local batch = specs(4)
		local outcome = integration.read(batch, { result(batch[1].file, "passed") }, "Studio exited")
		expect(#outcome.results).toBe(2)
		expect(outcome.results[2].file).toBe(batch[2].file)
		expect(outcome.results[2].error).toBe("Studio exited")
		expect(#outcome.left).toBe(2)
		expect(outcome.left[1].file).toBe(batch[3].file)
	end)

	test("a session Studio could not start fails every file with the reason", function()
		local outcome = integration.read(specs(2), { { sessionError = "no Run mode" } }, "unused")
		expect(#outcome.results).toBe(2)
		expect(outcome.results[2].error).toBe("no Run mode")
		expect(#outcome.left).toBe(0)
	end)

	test("the session's boot script asks for a Run session with every file", function()
		local script = boot.session({
			files = { { file = "integration/A.spec.luau", path = { "integration", "A.spec" } } },
			retries = 1,
			maxFailures = 0,
			timeout = 60,
		})
		expect(script).toContain("ExecuteRunModeAsync")
		expect(script).toContain("args.integration = true")
		expect(script).toContain('"integration/A.spec.luau"')
		expect(script).never.toContain("ExecuteMultiplayerTestAsync")
	end)

	test("a file's level comes from its suffix anywhere, or from the level folder that holds it", function()
		local roots = { unit = "tests/unit", integration = "tests/integration", e2e = "tests/e2e" }
		expect(discover.claims("tests/unit/shop/Buy.spec.luau", roots)).toEqual({ "unit" })
		expect(discover.claims("tests/integration/Saves.spec.lua", roots)).toEqual({ "integration" })
		expect(discover.claims("tests/shop/Buy.e2e.luau", roots)).toEqual({ "e2e" })
		expect(discover.claims("src/shop/Price.unit.luau", roots)).toEqual({ "unit" })
		-- A suffix wins over the folder.
		expect(discover.claims("tests/unit/Saves.integration.luau", roots)).toEqual({ "integration" })
		expect(discover.claims("tests/shared/helpers.luau", roots)).toEqual({})
		-- A folder inside another level's goes to its own level; an overlapping glob, which the run
		-- refuses, claims beside the folder.
		local nested = { unit = "tests", integration = "tests/integration", e2e = "**/*.flow.spec.luau" }
		expect(discover.claims("tests/integration/A.spec.luau", nested)).toEqual({ "integration" })
		expect(discover.claims("tests/shop/A.spec.luau", nested)).toEqual({ "unit" })
		expect(discover.claims("tests/Buy.flow.spec.luau", nested)).toEqual({ "unit", "e2e" })
		expect(discover.claims("src/Buy.flow.spec.luau", nested)).toEqual({ "e2e" })
	end)

	test("[studio] swap builds a game file from a test file, and leaves it out of coverage", function()
		local settings = config.defaults()
		settings.studio.swap = { "README.md=selene.toml" }
		local prepared: any = {
			["README.md"] = { source = "instrumented" },
			["src/A.luau"] = { source = "a" },
		}
		local sources = common.studioSources(settings, prepared) :: any
		expect(sources["README.md"]).toBe(fs.readFile("selene.toml"))
		expect(sources["src/A.luau"]).toBe("a")
		expect(prepared["README.md"]).toBeNil()
		expect(common.studioSources(config.defaults(), {})).toBeNil()
		settings.studio.swap = { "README.md" }
		expect(function()
			common.studioSources(settings, {})
		end).toThrow('"README.md" is not "game file=test file"')
		settings.studio.swap = { "README.md=missing.luau" }
		expect(function()
			common.studioSources(settings, {})
		end).toThrow("missing.luau is not a file")
	end)

	test("a .swap.luau file in a Studio level's folder stands in for the game file it mirrors", function()
		local folder = ".playthrough/work/test-swap"
		if fs.isDir(folder) then
			fs.removeDir(folder)
		end
		fs.writeDir(`{folder}/src/Config`)
		fs.writeDir(`{folder}/tests/integration/Config`)
		fs.writeFile(`{folder}/src/Config/Features.luau`, "return { on = false }")
		fs.writeFile(`{folder}/tests/integration/Config/Features.swap.luau`, "return { on = true }")
		local settings = config.defaults()
		settings.integration.specs = `{folder}/tests/integration`
		settings.run.specs = `{folder}/tests/e2e`
		settings.coverage.include = { `{folder}/src` }
		local game = `{folder}/src/Config/Features.luau`
		expect(common.swapFiles(settings)).toEqual({ `{game}={folder}/tests/integration/Config/Features.swap.luau` })
		local prepared: any = { [game] = { source = "instrumented" } }
		local sources = common.studioSources(settings, prepared) :: any
		expect(sources[game]).toBe("return { on = true }")
		expect(prepared[game]).toBeNil()
		fs.writeFile(`{folder}/tests/integration/Missing.swap.luau`, "return nil")
		expect(function()
			common.swapFiles(settings)
		end).toThrow("no game file Missing.luau")
		fs.removeDir(folder)
	end)

	test("a spec claimed by two levels is an error naming both", function()
		local settings = config.defaults()
		settings.unit.specs = "tests"
		settings.integration.specs = "tests/cli/levels/integration.*.luau"
		expect(function()
			common.specs(settings, common.UNIT)
		end).toThrow(
			"tests/cli/levels/integration.spec.luau is claimed by two levels, unit (tests) and integration (tests/cli/levels/integration.*.luau)"
		)
	end)
end)
