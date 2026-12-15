--!strict
-- Each MCP tool's answer, through the protocol, with a stand-in for the `playthrough` command
-- (no Studio) and a report folder written here: the shape agents rely on, and that it stays small.
local Playthrough = require("../../../packages/runtime/src")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local config = require("../../../packages/cli/src/config/config")
local json = require("../../../packages/cli/src/mcp/json")
local protocol = require("../../../packages/cli/src/mcp/protocol")
local tools = require("../../../packages/cli/src/mcp/tools")
local test, expect = Playthrough.test, Playthrough.expect

local ROOT = ".playthrough/work/test-mcp"
local SPEC = `{ROOT}/e2e/Shop.e2e.luau`

local function write(file: string, text: string)
	local folder = string.match(file, "^(.*)/[^/]*$") :: string
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
	fs.writeFile(file, text)
end

local RESULTS: { any } = {
	{
		file = SPEC,
		kind = "end-to-end",
		seconds = 3,
		logs = {},
		tests = {
			{
				name = "the shop › buys a sword",
				status = "failed",
				seconds = 1,
				line = 3,
				error = "expected Coins: 0\nbut found Coins: 100",
				snapshot = "ScreenGui DemoGui\n  button Shop",
				steps = { { name = "open the shop", seconds = 0.1 } },
				logs = { { source = "server", level = "error", message = "Buy failed: nil item", at = 0.5 } },
			},
			{ name = "the shop › opens", status = "passed", seconds = 1, steps = {}, logs = {}, flaky = true },
			{ name = "the shop › closes", status = "skipped", seconds = 0, steps = {}, logs = {} },
		} :: { any },
	},
	{
		file = `{ROOT}/e2e/Broken.e2e.luau`,
		kind = "end-to-end",
		seconds = 0,
		logs = {},
		tests = {},
		error = "the spec failed to load: oops",
	},
}

local SURVEY = {
	version = 1,
	at = 1700000000,
	project = "default.project.json",
	remotes = { { path = { "ReplicatedStorage", "Remotes", "Buy" }, class = "RemoteEvent" } },
	prompts = {},
	clickDetectors = {},
	guis = {
		{
			name = "Hud",
			enabled = true,
			buttons = { { name = "Shop", path = "Shop", text = "Shop", visible = true } },
			inputs = {},
		},
	},
	dataStores = {},
	modules = {},
	tools = {},
	spawns = { { "Workspace", "SpawnLocation" } },
	starterGuis = {},
}

local function fixture()
	if fs.isDir(ROOT) then
		fs.removeDir(ROOT)
	end
	write(SPEC, "local a = 1\nlocal b = 2\nexpect(coins).toBe(0)\nlocal c = 3\n")
	write(
		`{ROOT}/data/end-to-end.json`,
		serde.encode("json", {
			version = 1,
			kind = "end-to-end",
			startedAt = 1,
			seconds = 3,
			shards = 1,
			results = RESULTS,
			coverage = {
				lines = { ["src/Shop.luau"] = { 1, 2, 3, 5, 6 } },
				functions = { ["src/Shop.luau"] = { { name = "buy", line = 1 }, { name = "refund", line = 5 } } },
				branches = {},
				hits = { ["src/Shop.luau"] = "1:1,2:1,3:1,-1:1" },
				sources = {},
				threshold = 0,
			},
		})
	)
	local function run(at: number, status: string): any
		return {
			at = at,
			seconds = 1,
			passed = 0,
			failed = 0,
			flaky = 0,
			skipped = 0,
			broken = 0,
			tests = {
				["e2e/Shop › opens"] = { status = status, seconds = 1 },
				["e2e/Shop › steady"] = { status = "passed", seconds = 1 },
			},
		}
	end
	write(
		`{ROOT}/data/history.json`,
		serde.encode("json", { ["end-to-end"] = { run(1, "passed"), run(2, "failed"), run(3, "flaky") } })
	)
	write(`{ROOT}/survey.json`, serde.encode("json", SURVEY))
end

local calls: { { string } } = {}
local failing = false -- every playthrough command fails to start

local function context(): tools.Context
	local settings = config.load()
	settings.report.folder = ROOT
	settings.run.specs = `{ROOT}/e2e`
	settings.integration.specs = `{ROOT}/integration`
	return {
		settings = function()
			return settings
		end,
		exec = function(arguments, label)
			table.insert(calls, arguments)
			local log = `{ROOT}/mcp/{label}.log`
			local command = arguments[1]
			if failing then
				return { code = 2, stdout = "", output = "playthrough: could not start", log = log }
			elseif command == "test" then
				local file = string.match(arguments[2], "^%-%-json=(.+)$") :: string
				write(file, serde.encode("json", RESULTS))
				return { code = 1, stdout = "", output = "", log = log }
			elseif command == "list" then
				local listed = {
					version = 1,
					files = {
						{
							file = "e2e/Shop.e2e.luau",
							kind = "e2e",
							tests = { { name = "opens", line = 4 }, { name = "buys", line = 9 } },
						},
						{ file = "tests/unit/Price.spec.luau", kind = "unit", tests = { { name = "adds", line = 2 } } },
						{
							file = "tests/unit/Bad.spec.luau",
							kind = "unit",
							tests = {},
							error = "the spec failed to load: x",
						},
					},
				}
				return { code = 0, stdout = serde.encode("json", listed), output = "", log = log }
			elseif command == "doctor" then
				local text =
					"  ok    config (playthrough.toml)\n  FAIL  rojo is not installed (rokit add rojo-rbx/rojo)\n  ok    project default.project.json\n\n1 problem(s)\n"
				return { code = 2, stdout = text, output = text, log = log }
			elseif command == "survey" then
				return { code = 0, stdout = "", output = "", log = log } -- leaves the saved survey as it is
			elseif command == "inspect" then
				local text = serde.encode("json", { module = arguments[2], members = { { name = "total", line = 3 } } })
				return { code = 0, stdout = text, output = text, log = log }
			elseif command == "generate" then
				local text = serde.encode("json", {
					file = "tests/unit/Basket.spec.luau",
					written = not table.find(arguments, "--dry-run"),
					exists = false,
					text = "-- the whole spec",
					tests = { { name = "total returns a number", code = "...", snippet = "..." } },
				})
				return { code = 0, stdout = text, output = text, log = log }
			end
			return { code = 2, stdout = "", output = "playthrough: could not start", log = log }
		end,
	}
end

local function call(name: string, arguments: any): (any, boolean, string)
	local target: protocol.Server = {
		name = "playthrough",
		version = "test",
		instructions = "",
		tools = tools.TOOLS :: any,
		context = context(),
	}
	local line = protocol.line(
		target,
		json.encode({
			jsonrpc = "2.0",
			id = 1,
			method = "tools/call",
			params = {
				name = name,
				arguments = arguments,
				_meta = { ["io.modelcontextprotocol/protocolVersion"] = "2026-07-28" },
			},
		})
	) :: string
	local result = json.decode(line).result
	return result.structuredContent, result.isError, result.content[1].text
end

return Playthrough.spec(function()
	test.beforeEach(function()
		fixture()
		table.clear(calls)
		failing = false
	end)

	test("every tool has a name, a description and a closed schema", function()
		for _, tool in protocol.listing(tools.TOOLS :: any) do
			expect(string.match(tool.name, "^[%l%d_]+$")).toBeTruthy()
			expect(#tool.description > 20).toBe(true)
			expect(tool.inputSchema.additionalProperties).toBe(false)
		end
	end)

	test("run_tests passes the options to playthrough test and answers with counts and failures", function()
		local out, isError, text =
			call("run_tests", { level = "e2e", files = { "shop" }, grep = "buys", coverage = true })
		expect(isError).toBe(false)
		expect(calls[1][1]).toBe("test")
		expect(calls[1]).toContain("--e2e")
		expect(calls[1]).toContain("shop")
		expect(calls[1]).toContain("--grep=buys")
		expect(calls[1]).toContain("--coverage")
		expect(out.exitCode).toBe(1)
		expect(out.passed).toBe(1)
		expect(out.flaky).toBe(1)
		expect(out.failed).toBe(1)
		expect(out.skipped).toBe(1)
		expect(out.didNotRun).toBe(1)
		expect(out.failures[1]).toEqual({
			file = SPEC,
			line = 3,
			test = "the shop › buys a sword",
			error = "expected Coins: 0",
		})
		expect(out.failures[2]).toEqual({ file = `{ROOT}/e2e/Broken.e2e.luau`, error = "the spec failed to load: oops" })
		expect(out.log).toBe(`{ROOT}/mcp/run_tests.log`)
		expect(out.report).toBe(`{ROOT}/index.html`)
		expect(out.coverage.lines).toBe("60.0% (3/5)")
		-- Small: the screen, the logs and the full error stay out of the summary.
		expect(#text < 800).toBe(true)
	end)

	test("run_tests refuses a filter that is a flag or leaves the project", function()
		local _, isError, text = call("run_tests", { files = { "--studio=x" } })
		expect(isError).toBe(true)
		expect(text).toMatch("cannot start with")
		local _, outside, why = call("run_tests", { files = { "../other" } })
		expect(outside).toBe(true)
		expect(why).toMatch("leaves the project")
		expect(#calls).toBe(0)
	end)

	test("a run that cannot start is an error with the end of its output", function()
		local target = context()
		local exec = target.exec
		target.exec = function(_, label)
			local ran = exec({ "nothing" }, label)
			return ran
		end
		local runTests
		for _, tool in tools.TOOLS do
			if tool.name == "run_tests" then
				runTests = tool
			end
		end
		local ok, problem = pcall(runTests.run, {}, target)
		expect(ok).toBe(false)
		expect(tostring(problem)).toMatch("did not start")
		expect(tostring(problem)).toMatch("could not start")
	end)

	test("rerun_failed runs with --last-failed", function()
		local out = call("rerun_failed", {})
		expect(calls[1]).toContain("--last-failed")
		expect(out.failed).toBe(1)
	end)

	test("last_results reads the report without running", function()
		local out = call("last_results", {})
		expect(#calls).toBe(0)
		expect(out.failed).toBe(1)
		expect(out.failures[2].line).toBe(3)
		expect((call("last_results", { level = "unit" }))).toEqual({
			passed = 0,
			failed = 0,
			flaky = 0,
			skipped = 0,
			didNotRun = 0,
			failures = {},
			report = `{ROOT}/index.html`,
		})
	end)

	test("get_failure has the whole error, the source around it, the screen and the game's errors", function()
		local out = call("get_failure", { file = "Shop", test = "buys" })
		expect(out.error).toBe("expected Coins: 0\nbut found Coins: 100")
		expect(out.line).toBe(3)
		expect(out.source).toBe(" 1| local a = 1\n 2| local b = 2\n>3| expect(coins).toBe(0)\n 4| local c = 3\n 5| ")
		expect(out.screen).toMatch("button Shop")
		expect(out.gameLogs).toEqual({ "server error: Buy failed: nil item" })
		expect(out.steps).toEqual({ "open the shop" })
		expect(call("get_failure", { file = "Broken" }).error).toBe("the spec failed to load: oops")
		local _, isError, text = call("get_failure", { file = "Shop", test = "opens" })
		expect(isError).toBe(true)
		expect(text).toMatch("no failed test matches")
	end)

	test("flaky_tests finds the tests whose status changed, from the history", function()
		local out = call("flaky_tests", {})
		expect(#out.flaky).toBe(1)
		expect(out.flaky[1]).toEqual({
			test = "e2e/Shop › opens",
			kind = "end-to-end",
			runs = 3,
			passed = 1,
			failed = 1,
			flaky = 1,
			last = "flaky",
		})
	end)

	test("coverage_gaps lists the uncalled functions and the lines never run", function()
		local out = call("coverage_gaps", {})
		expect(out.total.lines).toBe("60.0% (3/5)")
		expect(out.files[1]).toEqual({
			file = "src/Shop.luau",
			lines = "60% (3/5)",
			missed = 2,
			uncalled = 1,
			uncalledFunctions = { "refund:5" },
			missedLines = "5-6",
		})
		local _, isError = call("coverage_gaps", { file = "nothing-matches" })
		expect(isError).toBe(false)
	end)

	test("list_tests counts per level and lists each test on one line", function()
		local out = call("list_tests", { limit = 2 })
		expect(out.levels.e2e).toEqual({ files = 1, tests = 2 })
		expect(out.levels.unit).toEqual({ files = 2, tests = 1 })
		expect(out.tests).toEqual({ "e2e e2e/Shop.e2e.luau:4 opens", "e2e e2e/Shop.e2e.luau:9 buys" })
		expect(out.moreTests).toBe(1)
		expect(out.loadErrors[1].file).toBe("tests/unit/Bad.spec.luau")
		expect(call("list_tests", { level = "unit" }).levels.e2e).toBeNil()
	end)

	test("doctor answers ready or not, with each problem", function()
		expect((call("doctor", {}))).toEqual({
			ready = false,
			passedChecks = 2,
			problems = { "rojo is not installed (rokit add rojo-rbx/rojo)" },
		})
	end)

	test("a failure's summary keeps its first line, and the reason a line ending in a colon introduces", function()
		expect(tools.firstLine("expected Coins: 0\nbut found Coins: 100", 240)).toBe("expected Coins: 0")
		expect(tools.firstLine("toBeAccessible(): got 1 issue:\n  text contrast 4.00:1, under 4.5:1\n  more", 240)).toBe(
			"toBeAccessible(): got 1 issue: text contrast 4.00:1, under 4.5:1"
		)
		expect(tools.firstLine("got 1 issue:", 240)).toBe("got 1 issue:")
		expect(tools.firstLine(string.rep("x", 300), 240)).toBe(string.rep("x", 240) .. "...")
	end)

	test("inspect_module gives the inspector's JSON, and a path outside the project is refused", function()
		expect(call("inspect_module", { module = "src/Basket.luau" }).members[1].name).toBe("total")
		local _, isError = call("inspect_module", { module = "../elsewhere/Basket.luau" })
		expect(isError).toBe(true)
	end)

	test("generate_tests names the spec and its tests, without their code", function()
		expect((call("generate_tests", { module = "src/Basket.luau", dryRun = true }))).toEqual({
			file = "tests/unit/Basket.spec.luau",
			written = false,
			existed = false,
			tests = { "total returns a number" },
		})
	end)

	test("get_config gives the settings and what set them", function()
		local out = call("get_config", {})
		expect(out.report.folder).toBe(ROOT)
		expect(out.sources).toBeNil()
	end)

	test("survey_game reuses the last survey and answers in a few lines", function()
		local out = call("survey_game", {})
		expect(#calls).toBe(0)
		expect(out.file).toBe(`{ROOT}/survey.json`)
		expect(out.summary[1]).toBe("Remotes (1): ReplicatedStorage.Remotes.Buy (RemoteEvent)")
		expect(out.summary).toContain("ScreenGui Hud: 1 button(s) shown (Shop), 0 hidden; 0 text box(es)")
		local _, isError, text = call("survey_game", { refresh = true })
		expect(calls[1]).toEqual({ "survey" })
		expect(isError).toBe(false)
		expect(#text > 0).toBe(true)
	end)

	test("generate_survey_specs writes into the levels' generated folders, and a dry run writes nothing", function()
		local dry = call("generate_survey_specs", { dryRun = true })
		expect(dry.dryRun).toBe(true)
		expect(fs.isDir(`{ROOT}/e2e/generated`)).toBe(false)
		local files = {}
		for _, written in dry.files do
			files[written.file] = written.status
		end
		expect(files[`{ROOT}/integration/generated/smoke/Smoke.integration.luau`]).toBe("created")
		expect(files[`{ROOT}/e2e/generated/remotes/Remotes.e2e.luau`]).toBe("created")
		expect(files[`{ROOT}/e2e/generated/interface/Interface.e2e.luau`]).toBe("created")
		expect(files[`{ROOT}/e2e/generated/world/Prompts.e2e.luau`]).toBeNil() -- no prompts
		local written = call("generate_survey_specs", {})
		expect(written.files[1].status).toBe("created")
		expect(fs.isFile(`{ROOT}/e2e/generated/join/Join.e2e.luau`)).toBe(true)
	end)

	test("e2e_targets hands back the survey's locators, remotes and world calls, and tests on request", function()
		local out = call("e2e_targets", {})
		expect(out.locators[1]).toEqual({
			code = 'getByRole("button", { name = "Shop", exact = true })',
			role = "button",
			at = "Hud > Shop",
		})
		expect(out.remotes[1]).toEqual({
			call = 'fireServer("ReplicatedStorage.Remotes.Buy", ...)',
			class = "RemoteEvent",
		})
		expect(out.tests).toBeNil()
		local withTests = call("e2e_targets", { withTests = true })
		expect(withTests.tests[1]).toMatch('^test%("clicking Shop opens what it should", function%(session%)')
		fs.removeFile(`{ROOT}/survey.json`)
		local _, isError, text = call("e2e_targets", {})
		expect(isError).toBe(true)
		expect(text).toMatch("call survey_game first")
	end)

	test("read_log reads a project file's last lines or its matches, never outside the project", function()
		write(`{ROOT}/mcp/run.log`, "one\ntwo ERROR here\nthree\n")
		expect(call("read_log", { path = `{ROOT}/mcp/run.log`, grep = "error" }).lines).toEqual({ "2| two ERROR here" })
		expect(call("read_log", { path = `{ROOT}/mcp/run.log`, tail = 2 }).lines).toEqual({ "3| three", "4| " })
		local _, isError, text = call("read_log", { path = "C:/Windows/win.ini" })
		expect(isError).toBe(true)
		expect(text).toMatch("outside the project")
	end)

	test(
		"run_tests takes a test name, headed Studio and a path inside the project, and clears the last results",
		function()
			local paths = require("../../../packages/cli/src/util/paths")
			call("run_tests", { test = "opens", headed = true, files = { paths.absolute("e2e/Shop.e2e.luau") } })
			call("run_tests", {})
			expect(calls[1]).toContain("--test=opens")
			expect(calls[1]).toContain("--headed")
			expect(calls[1]).toContain("e2e/Shop.e2e.luau")
			expect(fs.isFile(`{ROOT}/mcp/run_tests.json`)).toBe(true)
			-- More failures than the summary lists are counted, not listed.
			local most = tools.MAX_FAILURES
			tools.MAX_FAILURES = 1
			local out = call("run_tests", {})
			tools.MAX_FAILURES = most
			expect(#out.failures).toBe(1)
			expect(out.moreFailures).toBe(1)
		end
	)

	test("a command that fails, or a file or run that is not there, is the tool's error", function()
		failing = true
		local _, isError, text = call("list_tests", { files = { "e2e" } })
		expect(isError).toBe(true)
		expect(text).toBe("playthrough list failed (exit code 2): playthrough: could not start")
		expect(calls[1]).toEqual({ "list", "e2e" })
		_, _, text = call("inspect_module", { module = "src/Shop.luau" })
		expect(text).toBe("inspect failed (exit code 2):\nplaythrough: could not start")
		_, _, text =
			call("generate_tests", { module = "src/Shop.luau", level = "integration", member = "total", dryRun = true })
		expect(text).toBe("generate failed (exit code 2):\nplaythrough: could not start")
		expect(calls[3]).toEqual({
			"generate",
			"src/Shop.luau",
			"--json",
			"--level",
			"integration",
			"--member",
			"total",
			"--dry-run",
		})
		_, _, text = call("survey_game", { refresh = true })
		expect(text).toBe(
			`the survey did not run (exit code 2):\nplaythrough: could not start\nFull output: {ROOT}/mcp/survey_game.log`
		)
		fs.removeFile(`{ROOT}/survey.json`)
		_, _, text = call("generate_survey_specs", {})
		expect(text).toBe("no survey yet: call survey_game first")
		fs.removeFile(`{ROOT}/data/end-to-end.json`)
		_, _, text = call("coverage_gaps", {})
		expect(text).toBe("no coverage in the last runs: call run_tests with coverage = true first")
		_, _, text = call("read_log", { path = `{ROOT}/none.log` })
		expect(text).toBe(`no file {ROOT}/none.log`)
	end)

	test("a long error is cut, a test without a line has no source, and a log line can be empty", function()
		local results = {
			{
				file = SPEC,
				kind = "end-to-end",
				seconds = 1,
				logs = {},
				tests = {
					{
						name = "long",
						status = "failed",
						seconds = 1,
						error = string.rep("x", 4100),
						steps = {},
						logs = { { source = "server", level = "warning", at = 0 } },
					},
				},
			},
		}
		write(
			`{ROOT}/data/end-to-end.json`,
			serde.encode(
				"json",
				{ version = 1, kind = "end-to-end", startedAt = 1, seconds = 1, shards = 1, results = results }
			)
		)
		local out = call("get_failure", { file = SPEC })
		expect(out.error).toBe(string.rep("x", 4000) .. "\n... (100 more characters)")
		expect(out.source).toBeNil()
		expect(out.gameLogs).toEqual({ "server warning: " })
	end)

	test("coverage_gaps puts uncalled functions first, then the most lines missed, then the name", function()
		write(
			`{ROOT}/data/end-to-end.json`,
			serde.encode("json", {
				version = 1,
				kind = "end-to-end",
				startedAt = 1,
				seconds = 1,
				shards = 1,
				results = {},
				coverage = {
					lines = { ["src/A.luau"] = { 1, 2 }, ["src/C.luau"] = { 1, 2, 3 }, ["src/B.luau"] = { 1, 2, 3 } },
					functions = { ["src/A.luau"] = { { name = "open", line = 1 } } },
					branches = { ["src/B.luau"] = {} },
					hits = { ["src/B.luau"] = "1:1", ["src/C.luau"] = "1:1" },
					sources = {},
					threshold = 0,
				},
			})
		)
		local out = call("coverage_gaps", {})
		expect(out.files[1].file).toBe("src/A.luau")
		expect(out.files[2].file).toBe("src/B.luau")
		expect(out.files[3].file).toBe("src/C.luau")
	end)

	test("flaky_tests lists equally unsteady tests by name", function()
		local function run(at: number, status: string): any
			return {
				at = at,
				seconds = 1,
				passed = 0,
				failed = 0,
				flaky = 0,
				skipped = 0,
				broken = 0,
				tests = {
					["e2e/Shop › b"] = { status = status, seconds = 1 },
					["e2e/Shop › a"] = { status = status, seconds = 1 },
				},
			}
		end
		write(
			`{ROOT}/data/history.json`,
			serde.encode("json", { ["end-to-end"] = { run(1, "passed"), run(2, "flaky") } })
		)
		local out = call("flaky_tests", {})
		expect(out.flaky[1].test).toBe("e2e/Shop › a")
		expect(out.flaky[2].test).toBe("e2e/Shop › b")
	end)

	test("e2e_targets hands back the world calls for prompts and click detectors", function()
		local surveyed = table.clone(SURVEY)
		surveyed.prompts =
			{ { path = { "Workspace", "Door", "Prompt" }, action = "Open", object = "Door", hold = 0, distance = 10 } }
		surveyed.clickDetectors = { { path = { "Workspace", "Button", "ClickDetector" }, distance = 32 } } :: any
		write(`{ROOT}/survey.json`, serde.encode("json", surveyed))
		local out = call("e2e_targets", {})
		expect(out.world[1].what).toBe("Open Door: Workspace.Door.Prompt")
		expect(out.world[2].what).toBe("Button: Workspace.Button.ClickDetector")
	end)
end)
