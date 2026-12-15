--!strict
-- The MCP server's tools, one entry each. Every tool answers small: counts, the failures with
-- their message and file:line, and paths to the full logs and reports to read only when needed.
--
-- Tools that run something run the `playthrough` command itself (context.exec), with fixed
-- subcommands and checked arguments: never a shell, never a path outside the project. The rest
-- read what runs leave in the report folder (data/<kind>.json, data/history.json, survey.json).
--
-- Adding a tool is one entry in TOOLS: a name, a description, its arguments' schema and `run`.
-- A command that prints JSON is a few lines: see inspect_module.

local fs = require("@lune/fs")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local config = require("../config/config")
local json = require("./json")
local paths = require("../util/paths")
local site = require("../report/site")
local specsWriter = require("../survey/specs")
local summary = require("../coverage/summary")
local survey = require("../survey/survey")
local targets = require("../survey/targets")
local traceReport = require("../report/trace")

type Tool = {
	name: string,
	title: string?,
	description: string,
	input: { [string]: any },
	required: { string }?,
	readOnly: boolean?,
	run: (arguments: { [string]: any }, context: Context) -> any,
}

-- `output` is stdout and stderr together, as the log holds them.
export type Exec = { code: number, stdout: string, output: string, log: string }
export type Context = {
	settings: () -> config.Config,
	-- Runs `playthrough <arguments>` in the project; `label` names its log (<report>/mcp/<label>.log).
	exec: (arguments: { string }, label: string) -> Exec,
}

local tools = {}

tools.MAX_FAILURES = 10 -- failures listed in a run's summary; get_failure has the rest
tools.MESSAGE = 240 -- characters of a failure's message in a summary

local function mcpFolder(settings: config.Config): string
	return paths.join(settings.report.folder, "mcp")
end

-- A path the caller gave, as a path inside the project; an error for one outside it.
function tools.inside(path: string): string
	local normal = paths.normalize(path)
	if paths.isAbsolute(normal) then
		local root = paths.absolute("") -- the working folder, with no "/." at its end
		if string.lower(string.sub(normal, 1, #root + 1)) ~= string.lower(root .. "/") then
			error(`{path} is outside the project`, 0)
		end
		normal = string.sub(normal, #root + 2)
	end
	for _, segment in paths.segments(normal) do
		if segment == ".." then
			error(`{path} leaves the project folder ("..")`, 0)
		end
	end
	return normal
end

function tools.firstLine(text: string?, limit: number): string?
	if not text then
		return nil
	end
	local line = string.match(text, "^[^\r\n]*") or text
	-- A line ending in ":" introduces the reason ("got 1 issue:"), so the reason comes with it.
	local reason = if string.match(line, ":%s*$") then string.match(text, "^[^\r\n]*\r?\n%s*([^\r\n]+)") else nil
	if reason then
		line = string.gsub(line, "%s*$", "") .. " " .. reason
	end
	return if #line > limit then string.sub(line, 1, limit) .. "..." else line
end

local function tail(text: string, count: number): { string }
	local lines = {}
	for line in string.gmatch(text, "[^\r\n]+") do
		table.insert(lines, line)
	end
	return { table.unpack(lines, math.max(1, #lines - count + 1), #lines) }
end

-- Counts and the first failures of a list of file results (any levels).
function tools.summarize(results: { Protocol.FileResult }, limit: number?): any
	local totals = { passed = 0, failed = 0, flaky = 0, skipped = 0, didNotRun = 0 }
	local failures = {}
	local more = 0
	local function add(entry: any)
		if #failures < (limit or tools.MAX_FAILURES) then
			table.insert(failures, entry)
		else
			more += 1
		end
	end
	for _, result in results do
		if result.error then
			totals.didNotRun += 1
			add({ file = result.file, error = tools.firstLine(result.error, tools.MESSAGE) })
		end
		for _, test in result.tests do
			if test.status == "passed" then
				totals.passed += 1
				if test.flaky then
					totals.flaky += 1
				end
			elseif test.status == "failed" then
				totals.failed += 1
				add({
					file = result.file,
					line = test.line,
					test = test.name,
					error = tools.firstLine(test.error, tools.MESSAGE),
				})
			else
				totals.skipped += 1
			end
		end
	end
	local out: any = totals
	out.failures = failures
	out.moreFailures = if more > 0 then more else nil
	return out
end

-- The last run of each level, from the report folder.
local function lastRuns(settings: config.Config): { [string]: any }
	return site.runs(settings.report.folder)
end

-- Every file result of the last runs, each with its kind.
local function lastResults(settings: config.Config, level: string?): { Protocol.FileResult }
	local all = {}
	local wanted = if level == "e2e" then "end-to-end" else level
	for kind, doc in lastRuns(settings) do
		if wanted == nil or wanted == kind then
			for _, result in doc.results do
				result.kind = kind
				table.insert(all, result)
			end
		end
	end
	table.sort(all, function(a, b)
		return a.file < b.file
	end)
	return all
end

-- Lines of a file around `line`, numbered, the line itself marked.
local function snippet(file: string, line: number?): string?
	if not line or not fs.isFile(file) then
		return nil
	end
	local lines = string.split(string.gsub(fs.readFile(file), "\r\n", "\n"), "\n")
	local out = {}
	for number = math.max(1, line - 3), math.min(#lines, line + 3) do
		table.insert(out, `{if number == line then ">" else " "}{number}| {lines[number]}`)
	end
	return table.concat(out, "\n")
end

local function cap(text: string?, limit: number): string?
	if not text or #text <= limit then
		return text
	end
	return string.sub(text, 1, limit) .. `\n... ({#text - limit} more characters)`
end

local LEVEL = {
	type = "string",
	enum = { "unit", "integration", "e2e" },
	description = "One level; all levels with specs when left out",
}

-- `playthrough test` with the run's options, summarised.
local function runTests(input: { [string]: any }, context: Context, label: string): any
	local settings = context.settings()
	local folder = mcpFolder(settings)
	local resultsFile = paths.join(folder, `{label}.json`)
	if fs.isFile(resultsFile) then
		fs.removeFile(resultsFile)
	end
	local arguments = { "test", `--json={resultsFile}` }
	if input.level then
		table.insert(arguments, `--{input.level}`)
	end
	for _, filter in input.files or {} do
		if string.sub(filter, 1, 1) == "-" then
			error(`a file filter cannot start with "-": {filter}`, 0)
		end
		table.insert(arguments, tools.inside(filter))
	end
	if input.grep then
		table.insert(arguments, `--grep={input.grep}`)
	end
	if input.test then
		table.insert(arguments, `--test={input.test}`)
	end
	if input.lastFailed then
		table.insert(arguments, "--last-failed")
	end
	if input.coverage then
		table.insert(arguments, "--coverage")
	end
	if input.headed then
		table.insert(arguments, "--headed")
	end
	local started = os.clock()
	local ran = context.exec(arguments, label)
	if not fs.isFile(resultsFile) then
		-- Exit code 2: the run could not start. The reason is in the last lines.
		error(
			`the run did not start (exit code {ran.code}):\n{table.concat(tail(ran.output, 12), "\n")}\nFull output: {ran.log}`,
			0
		)
	end
	local results = json.decode(fs.readFile(resultsFile))
	local out = tools.summarize(results)
	out.exitCode = ran.code
	out.seconds = math.floor((os.clock() - started) * 10 + 0.5) / 10
	out.log = ran.log
	out.results = resultsFile
	out.report = paths.join(settings.report.folder, "index.html")
	if input.coverage then
		local gaps = tools.coverage(settings)
		out.coverage = if gaps then gaps.total else nil
	end
	return out
end

-- Coverage of the last runs, every level's hits added up: the total and each file's gaps.
function tools.coverage(settings: config.Config): any?
	local lines: { [string]: { number } } = {}
	local functions: summary.Functions = {}
	local branches: summary.Branches = {}
	local hits: Protocol.Coverage = {}
	local measured = false
	for _, doc in lastRuns(settings) do
		local coverage = doc.coverage
		if coverage then
			measured = true
			for file, list in coverage.lines do
				lines[file] = lines[file] or list
			end
			for file, list in coverage.functions or {} do
				functions[file] = functions[file] or list
			end
			for file, list in coverage.branches or {} do
				branches[file] = branches[file] or list
			end
			Protocol.mergeCoverage(hits, coverage.hits or {})
		end
	end
	if not measured then
		return nil
	end
	local built = summary.build(lines, hits, functions, branches)
	local function percent(covered: number, total: number): string
		return string.format("%.1f%% (%d/%d)", if total == 0 then 100 else covered / total * 100, covered, total)
	end
	return {
		built = built,
		total = {
			lines = percent(built.covered, built.total),
			functions = percent(built.functionsCovered, built.functionsTotal),
			branches = percent(built.branchesCovered, built.branchesTotal),
		},
	}
end

local TOOLS: { Tool } = {
	{
		name = "list_tests",
		title = "List tests",
		description = "Spec files and their tests without running anything: counts per level, then one line per test (level file:line name). Use to find a test's exact name for run_tests.",
		input = {
			level = LEVEL,
			files = {
				type = "array",
				items = { type = "string" },
				description = "Keep spec files whose path contains any of these",
			},
			limit = {
				type = "integer",
				minimum = 1,
				maximum = 1000,
				description = "Tests listed at most (default 200)",
			},
		},
		readOnly = true,
		run = function(input, context)
			local arguments = { "list" }
			for _, filter in input.files or {} do
				table.insert(arguments, tools.inside(filter))
			end
			local ran = context.exec(arguments, "list_tests")
			local ok, listed = pcall(json.decode, ran.stdout)
			if not ok or type(listed) ~= "table" or type(listed.files) ~= "table" then
				error(`playthrough list failed (exit code {ran.code}): {table.concat(tail(ran.output, 8), "\n")}`, 0)
			end
			local wanted = if input.level == "e2e" then "e2e" else input.level
			local counts, lines, broken = {}, {}, {}
			local limit = input.limit or 200
			local total = 0
			for _, file in listed.files do
				if wanted and file.kind ~= wanted then
					continue
				end
				local count = counts[file.kind] or { files = 0, tests = 0 }
				counts[file.kind] = count
				count.files += 1
				count.tests += #(file.tests or {})
				if file.error then
					table.insert(broken, { file = file.file, error = tools.firstLine(file.error, tools.MESSAGE) })
				end
				for _, test in file.tests or {} do
					total += 1
					if #lines < limit then
						table.insert(
							lines,
							`{file.kind} {file.file}:{test.line or 0} {test.name}{if test.skip then " (skipped)" else ""}`
						)
					end
				end
			end
			return {
				levels = json.object(counts),
				tests = lines,
				moreTests = if total > #lines then total - #lines else nil,
				loadErrors = if #broken > 0 then broken else nil,
			}
		end,
	},
	{
		name = "run_tests",
		title = "Run tests",
		description = "Runs the project's specs (playthrough test) and returns counts and up to 10 failures with file, line, test and the first line of the error, plus paths to the full output log, the JSON results and the HTML report. Use get_failure for one failure's detail. Unit specs take seconds; integration and e2e start Roblox Studio (out of sight on Windows) and take minutes. One run at a time.",
		input = {
			level = LEVEL,
			files = {
				type = "array",
				items = { type = "string" },
				description = "Keep spec files whose path contains any of these",
			},
			grep = { type = "string", description = "Only tests whose full name contains this" },
			test = { type = "string", description = "Only the test with this exact full name" },
			lastFailed = { type = "boolean", description = "Only the tests that failed last time" },
			coverage = { type = "boolean", description = "Measure coverage too (adds the totals; see coverage_gaps)" },
			headed = { type = "boolean", description = "Show Studio's windows" },
		},
		run = function(input, context)
			return runTests(input, context, "run_tests")
		end,
	},
	{
		name = "rerun_failed",
		title = "Rerun failed tests",
		description = "Runs only the tests that failed in the last run of each level (playthrough test --last-failed); returns what run_tests returns.",
		input = { level = LEVEL },
		run = function(input, context)
			return runTests({ level = input.level, lastFailed = true }, context, "rerun_failed")
		end,
	},
	{
		name = "last_results",
		title = "Last results",
		description = "The last run of each level as run_tests summarises it, read from the report without running anything: what failed last time, after a restart or a run started elsewhere.",
		input = { level = LEVEL },
		readOnly = true,
		run = function(input, context)
			local settings = context.settings()
			local out = tools.summarize(lastResults(settings, input.level))
			out.report = paths.join(settings.report.folder, "index.html")
			return out
		end,
	},
	{
		name = "get_failure",
		title = "Failure detail",
		description = "Everything about one failed test from the last run: the whole error, the spec lines around it, the player's screen as text, the game's errors and warnings, steps, earlier attempts, and the trace page when there is one.",
		input = {
			file = { type = "string", description = "The spec file (as run_tests lists it, or a part of its path)" },
			test = {
				type = "string",
				description = "The test's full name or a part of it; the file's first failure when left out",
			},
		},
		required = { "file" },
		readOnly = true,
		run = function(input, context)
			local settings = context.settings()
			for _, result in lastResults(settings) do
				if result.file ~= input.file and not string.find(result.file, input.file, 1, true) then
					continue
				end
				if result.error and not input.test then
					return {
						file = result.file,
						kind = result.kind,
						error = cap(result.error, 4000),
						logs = result.logs,
					}
				end
				for _, test in result.tests do
					local named = input.test == nil
						or test.name == input.test
						or string.find(test.name, input.test, 1, true) ~= nil
					if named and test.status == "failed" then
						local logs = {}
						for _, entry in (test.logs or {}) :: { any } do
							if #logs < 10 then
								table.insert(
									logs,
									`{entry.source} {entry.level}: {tools.firstLine(entry.message, 300) or ""}`
								)
							end
						end
						local steps = {}
						for _, step in (test.steps or {}) :: { any } do
							table.insert(steps, step.name)
						end
						return {
							file = result.file,
							kind = result.kind,
							test = test.name,
							line = test.line,
							error = cap(test.error, 4000),
							source = snippet(result.file, test.line),
							screen = cap(test.snapshot, 3000),
							gameLogs = if #logs > 0 then logs else nil,
							steps = if #steps > 0 then steps else nil,
							earlier = test.earlier,
							trace = if test.trace and fs.isFile(traceReport.FILE) then traceReport.FILE else nil,
						}
					end
				end
			end
			error(
				`no failed test matches file "{input.file}"{if input.test then ` and test "{input.test}"` else ""} in the last run (see last_results)`,
				0
			)
		end,
	},
	{
		name = "flaky_tests",
		title = "Flaky tests",
		description = "Tests whose status changed over the recent runs kept in the report's history (passed after a retry, or both passed and failed), most unsteady first.",
		input = {
			limit = { type = "integer", minimum = 1, maximum = 100, description = "Tests listed at most (default 10)" },
		},
		readOnly = true,
		run = function(input, context)
			local settings = context.settings()
			local found = {}
			for kind, runs in site.history(settings.report.folder) do
				local byTest: { [string]: any } = {}
				for _, run in runs do
					for id, test in run.tests do
						local entry = byTest[id]
							or { test = id, kind = kind, runs = 0, passed = 0, failed = 0, flaky = 0 }
						byTest[id] = entry
						entry.runs += 1
						if test.status == "passed" or test.status == "failed" or test.status == "flaky" then
							entry[test.status] += 1
						end
						entry.last = test.status
					end
				end
				for _, entry in byTest do
					if entry.flaky > 0 or (entry.passed > 0 and entry.failed > 0) then
						entry.unsteady = (entry.flaky + math.min(entry.passed, entry.failed)) / entry.runs
						table.insert(found, entry)
					end
				end
			end
			table.sort(found, function(a, b)
				return if a.unsteady == b.unsteady then a.test < b.test else a.unsteady > b.unsteady
			end)
			local limit = input.limit or 10
			local listed = { table.unpack(found, 1, math.min(#found, limit)) }
			for _, entry in listed do
				entry.unsteady = nil
			end
			return {
				flaky = listed,
				more = if #found > limit then #found - limit else nil,
				history = site.historyFile(settings.report.folder),
			}
		end,
	},
	{
		name = "coverage_gaps",
		title = "Coverage gaps",
		description = "From the last runs with coverage (run_tests with coverage = true): the totals, then the files with the most not covered, each with its functions never called and the line ranges never run. Write a test of the behaviour those lines hold.",
		input = {
			limit = { type = "integer", minimum = 1, maximum = 100, description = "Files listed at most (default 10)" },
			file = { type = "string", description = "Only files whose path contains this" },
		},
		readOnly = true,
		run = function(input, context)
			local measured = tools.coverage(context.settings())
			if not measured then
				error("no coverage in the last runs: call run_tests with coverage = true first", 0)
			end
			local files = {}
			for _, file in measured.built.files do
				if #file.missed > 0 and (input.file == nil or string.find(file.file, input.file, 1, true)) then
					local uncalled = {}
					for _, fn in file.functions do
						if fn.calls == 0 then
							table.insert(uncalled, `{fn.name}:{fn.line}`)
						end
					end
					local ranges = summary.ranges(file.missed, file.lines)
					table.insert(files, {
						file = file.file,
						lines = string.format("%.0f%% (%d/%d)", file.percent, file.covered, file.total),
						missed = #file.missed,
						uncalled = #uncalled,
						uncalledFunctions = if #uncalled > 0
							then { table.unpack(uncalled, 1, math.min(#uncalled, 10)) }
							else nil,
						missedLines = if #ranges > 300 then string.sub(ranges, 1, 300) .. "..." else ranges,
					})
				end
			end
			-- What matters first: functions nothing calls, then the most lines missed.
			table.sort(files, function(a, b)
				if a.uncalled ~= b.uncalled then
					return a.uncalled > b.uncalled
				end
				return if a.missed == b.missed then a.file < b.file else a.missed > b.missed
			end)
			local limit = input.limit or 10
			return {
				total = measured.total,
				files = { table.unpack(files, 1, math.min(#files, limit)) },
				moreFiles = if #files > limit then #files - limit else nil,
			}
		end,
	},
	{
		name = "inspect_module",
		title = "Inspect a module",
		description = "What a ModuleScript exports, read from its source without running it: each function with its parameters, types, optional parameters and line, its type declarations, the specs that require it and which functions they test. Call it before writing a unit spec by hand.",
		input = { module = { type = "string", description = "The module's path, inside the project" } },
		required = { "module" },
		readOnly = true,
		run = function(input, context)
			local ran = context.exec({ "inspect", tools.inside(input.module), "--json" }, "inspect_module")
			local ok, inspected = pcall(json.decode, ran.stdout)
			if ran.code ~= 0 or not ok then
				error(`inspect failed (exit code {ran.code}):\n{table.concat(tail(ran.output, 12), "\n")}`, 0)
			end
			return inspected
		end,
	},
	{
		name = "generate_tests",
		title = "Write a module's tests",
		description = "Writes a test for each function of a module no spec tests yet, into its spec (made at the level's mirror path if missing): typed arguments, edge cases per parameter, checks that run, and a TODO for each exact value. An existing spec only gains tests. Returns the spec's path and the tests' names, not their code: read the file to fill the TODOs.",
		input = {
			module = { type = "string", description = "The module's path, inside the project" },
			level = {
				type = "string",
				enum = { "unit", "integration" },
				description = "The spec's level (default unit)",
			},
			member = { type = "string", description = "Only this function's tests" },
			dryRun = { type = "boolean", description = "Say what would be written, write nothing" },
		},
		required = { "module" },
		run = function(input, context)
			local arguments = { "generate", tools.inside(input.module), "--json" }
			if input.level then
				table.insert(arguments, "--level")
				table.insert(arguments, input.level)
			end
			if input.member then
				table.insert(arguments, "--member")
				table.insert(arguments, input.member)
			end
			if input.dryRun then
				table.insert(arguments, "--dry-run")
			end
			local ran = context.exec(arguments, "generate_tests")
			local ok, generated = pcall(json.decode, ran.stdout)
			if ran.code ~= 0 or not ok then
				error(`generate failed (exit code {ran.code}):\n{table.concat(tail(ran.output, 12), "\n")}`, 0)
			end
			local names = {}
			for _, written in generated.tests do
				table.insert(names, written.name)
			end
			-- The file text and snippets stay out: the agent reads the spec only to fill its TODOs.
			return { file = generated.file, written = generated.written, existed = generated.exists, tests = names }
		end,
	},
	{
		name = "get_config",
		title = "Project settings",
		description = "The project's playthrough.toml as resolved: the levels' spec folders, Studio, coverage and report settings, and which keys the file or the environment set.",
		input = {},
		readOnly = true,
		run = function(_, context)
			local settings = table.clone(context.settings()) :: any
			local set = settings.sources
			settings.sources = nil
			settings.changed = if next(set) then json.object(set) else nil
			return settings
		end,
	},
	{
		name = "doctor",
		title = "Check the setup",
		description = "Checks what a run needs (the config, Roblox Studio, Rojo, the project, spec folders, the runtime): ready or not, and each problem with what to do.",
		input = {},
		readOnly = true,
		run = function(_, context)
			local ran = context.exec({ "doctor" }, "doctor")
			local problems, ok = {}, 0
			for line in string.gmatch(ran.output, "[^\r\n]+") do
				local status, text = string.match(line, "^%s+(%a+)%s+(.+)$")
				if status == "FAIL" then
					table.insert(problems, text)
				elseif status == "ok" then
					ok += 1
				end
			end
			return { ready = ran.code == 0, passedChecks = ok, problems = problems }
		end,
	},
	{
		name = "survey_game",
		title = "Survey the game",
		description = "What the game has: remotes (with Remo names), ProximityPrompts, ClickDetectors, the ScreenGuis a player has on join with their buttons and text boxes, DataStore names, ModuleScripts, Tools and spawns. Reuses the last survey unless refresh = true (a survey starts Studio with one player, about a minute). The full survey is in the file it names.",
		input = {
			refresh = { type = "boolean", description = "Survey again in Studio instead of reusing the last survey" },
		},
		run = function(input, context)
			local settings = context.settings()
			local found = if input.refresh then nil else survey.load(settings)
			if not found then
				local ran = context.exec({ "survey" }, "survey_game")
				found = survey.load(settings)
				if ran.code ~= 0 or not found then
					error(
						`the survey did not run (exit code {ran.code}):\n{table.concat(tail(ran.output, 12), "\n")}\nFull output: {ran.log}`,
						0
					)
				end
			end
			local surveyed = found :: survey.Survey
			return {
				summary = string.split(survey.text(surveyed, 20), "\n"),
				surveyedAt = surveyed.at,
				file = survey.file(settings),
			}
		end,
	},
	{
		name = "generate_survey_specs",
		title = "Write specs from the survey",
		description = "Writes plain, editable specs from the last survey (survey_game): integration smoke (modules require, no server errors) and DataStore round trips; e2e remotes against bad arguments, a clean join within perf budgets, buttons accessible and clickable, layout on screen, each ProximityPrompt, each ClickDetector and each Tool. Never overwrites a file someone edited. dryRun = true only says what it would write.",
		input = {
			dryRun = { type = "boolean", description = "Say what would be written, write nothing" },
		},
		run = function(input, context)
			local settings = context.settings()
			local found = survey.load(settings)
			if not found then
				error("no survey yet: call survey_game first", 0)
			end
			local written = specsWriter.write(specsWriter.plan(found, settings), input.dryRun == true)
			return { files = written, dryRun = input.dryRun == true }
		end,
	},
	{
		name = "e2e_targets",
		title = "What e2e specs can reach",
		description = "From the last survey (survey_game), the game's elements as code for an end-to-end spec: a locator per button and text box (after `session:client(1):`, with its ScreenGui path and whether it is hidden on join), each remote with the call that fires it, and the call that triggers each ProximityPrompt or clicks each ClickDetector's part. withTests = true adds a whole test per element. Call it before writing an e2e spec by hand.",
		input = {
			withTests = { type = "boolean", description = "Also return a whole test per element (longer)" },
		},
		readOnly = true,
		run = function(input, context)
			local found = survey.load(context.settings())
			if not found then
				error("no survey yet: call survey_game first", 0)
			end
			local built = targets.build(found)
			local locators = {}
			for _, locator in built.locators do
				table.insert(locators, {
					code = locator.code,
					role = locator.role,
					at = `{locator.gui} > {locator.path}`,
					hidden = if locator.visible then nil else true,
				})
			end
			local remotes = {}
			for _, remote in built.remotes do
				local method = if remote.class == "RemoteFunction" then "invokeServer" else "fireServer"
				table.insert(
					remotes,
					{ call = `{method}({string.format("%q", remote.name)}, ...)`, class = remote.class }
				)
			end
			local world = {}
			for _, list in { built.prompts, built.clickDetectors } do
				for _, entry in list do
					table.insert(world, { call = entry.call, what = `{entry.label}: {entry.path}` })
				end
			end
			local tests = nil
			if input.withTests then
				tests = {}
				for _, each in built.tests do
					table.insert(tests, each.code)
				end
			end
			return {
				surveyedAt = built.at,
				locators = locators,
				remotes = remotes,
				world = world,
				tools = #built.tools,
				tests = tests,
			}
		end,
	},
	{
		name = "read_log",
		title = "Read a log",
		description = "Lines of a file in the project (a log, results or report file a tool named): those containing `grep`, or the last `tail` lines, numbered, at most 100. Reads instead of dumping a whole log.",
		input = {
			path = { type = "string", description = "The file, inside the project" },
			grep = { type = "string", description = "Only lines containing this (plain text, case-insensitive)" },
			tail = {
				type = "integer",
				minimum = 1,
				maximum = 100,
				description = "The last n lines (default 40), when no grep",
			},
		},
		required = { "path" },
		readOnly = true,
		run = function(input)
			local file = tools.inside(input.path)
			if not fs.isFile(file) then
				error(`no file {file}`, 0)
			end
			local lines = string.split(string.gsub(fs.readFile(file), "\r\n", "\n"), "\n")
			local picked = {}
			if input.grep then
				local needle = string.lower(input.grep)
				for number, line in lines do
					if string.find(string.lower(line), needle, 1, true) then
						table.insert(picked, `{number}| {string.sub(line, 1, 400)}`)
					end
				end
			else
				local count = input.tail or 40
				for number = math.max(1, #lines - count + 1), #lines do
					table.insert(picked, `{number}| {string.sub(lines[number], 1, 400)}`)
				end
			end
			local shown = { table.unpack(picked, 1, math.min(#picked, 100)) }
			return {
				file = file,
				totalLines = #lines,
				lines = shown,
				more = if #picked > 100 then #picked - 100 else nil,
			}
		end,
	},
}

tools.TOOLS = TOOLS

return tools
