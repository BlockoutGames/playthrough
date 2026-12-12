--!strict
-- playthrough: the command-line runner.
--
--   playthrough run [filters...]   build the test place and run the spec files
--   playthrough init               add playthrough.toml and an example spec
--   playthrough doctor             check Studio, Rojo, the config and the runtime
--   playthrough help | --version
--
-- Exit codes: 0 every test passed, 1 a test failed or a spec file did not run, 2 the run could
-- not start (no Studio, a build error, a bad option).

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local task = require("@lune/task")
local args = require("./args")
local boot = require("./boot")
local config = require("./config")
local discover = require("./discover")
local embedded = require("./embedded")
local paths = require("./paths")
local place = require("./place")
local report = require("./report")
local studio = require("./studio")

local VERSION = embedded.version

local HELP = [[
playthrough — end-to-end tests for Roblox games, in a real Studio session.

Usage
  playthrough run [filters...] [options]   Run the spec files (*.e2e.luau)
  playthrough init                         Add playthrough.toml and an example spec
  playthrough doctor                       Check that everything a run needs is here
  playthrough help                         Show this
  playthrough --version                    Print the version

Options for run
  --grep <text>       Only tests whose name contains the text
  --workers <n>       Studio instances side by side (default from playthrough.toml, else 1)
  --timeout <s>       Seconds per spec file, Studio's start included (default 300)
  --junit <file>      Also write a JUnit XML report (for CI)
  --json <file>       Also write the raw results as JSON
  --studio <path>     Use this RobloxStudioBeta executable
  --config <file>     Read this file instead of playthrough.toml
  --keep              Keep each spec's Studio log in .playthrough/

Filters keep the spec files whose path contains any of them: playthrough run shop

Docs: https://github.com/BlockoutGames/playthrough
]]

local function fail(message: string, code: number?): never
	stdio.ewrite(`playthrough: {message}\n`)
	process.exit(code or 2)
	error("unreachable")
end

local EXAMPLE_SPEC = [[
--!strict
-- An example Playthrough spec. Each test drives a real client through its screen.
-- Docs: https://github.com/BlockoutGames/playthrough/blob/main/docs/writing-tests.md

local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("the game loads for a player", function(session)
		local player = session:client(1)
		expect(player.player.Parent).toBe(game:GetService("Players"))
		print(player:snapshot())
	end)
end)
]]

local EXAMPLE_CONFIG = [[
# Playthrough settings. Every key is optional; these are the defaults.
# Docs: https://github.com/BlockoutGames/playthrough/blob/main/docs/configuration.md

project = "default.project.json"   # the Rojo project the test place is built from
specs = "e2e"                      # the folder searched for *.e2e.luau files
runtime = "DevPackages/Playthrough" # where specs require Playthrough from
timeout = 300                      # seconds per spec file, Studio's start included
workers = 1                        # Studio instances run side by side
]]

local function init()
	if fs.isFile(config.FILE) then
		print(`{config.FILE} already exists; left as it is`)
	else
		fs.writeFile(config.FILE, EXAMPLE_CONFIG)
		print(`wrote {config.FILE}`)
	end
	if not fs.isDir("e2e") then
		fs.writeDir("e2e")
	end
	local example = "e2e/Example.e2e.luau"
	if fs.isFile(example) then
		print(`{example} already exists; left as it is`)
	else
		fs.writeFile(example, EXAMPLE_SPEC)
		print(`wrote {example}`)
	end
	if fs.isFile(".gitignore") then
		local ignore = fs.readFile(".gitignore")
		if not string.find(ignore, "%.playthrough/") then
			local separator = if ignore == "" or string.sub(ignore, -1) == "\n" then "" else "\n"
			fs.writeFile(".gitignore", ignore .. separator .. ".playthrough/\n")
			print("added .playthrough/ to .gitignore")
		end
	end
	print("next: playthrough doctor, then playthrough run")
end

local function doctor(parsed: args.Parsed): number
	local problems = 0
	local function line(ok: boolean, text: string)
		print(`  {if ok then "ok  " else "FAIL"}  {text}`)
		if not ok then
			problems += 1
		end
	end
	local loaded, settings = pcall(config.load, args.text(parsed, "config"))
	line(
		loaded,
		if loaded then `config ({if fs.isFile(config.FILE) then config.FILE else "defaults"})` else tostring(settings)
	)
	local found, executable = pcall(studio.find, args.text(parsed, "studio") or (loaded and settings.studio or nil))
	line(found, if found then `Roblox Studio at {executable}` else tostring(executable))
	local ran, rojo = pcall(process.exec, "rojo", { "--version" })
	line(
		ran and rojo.ok,
		if ran and rojo.ok
			then `rojo {string.gsub(rojo.stdout, "%s+$", "")}`
			else "rojo is not installed (rokit add rojo-rbx/rojo)"
	)
	if loaded then
		line(fs.isFile(settings.project), `Rojo project {settings.project}`)
		local listed, specs = pcall(discover.specs, settings.specs)
		line(listed, if listed then `{#specs} spec file(s) in {settings.specs}` else tostring(specs))
		local fromProject = fs.isFile(settings.runtime .. ".luau") or fs.isDir(settings.runtime)
		line(
			fromProject or embedded.runtime ~= nil,
			if fromProject
				then `runtime from the project ({settings.runtime})`
				else `runtime built into playthrough {VERSION} (install the Wally package for editor types)`
		)
	end
	print(if problems == 0 then "\nready to run" else `\n{problems} problem(s)`)
	return if problems == 0 then 0 else 2
end

local function run(parsed: args.Parsed): number
	local settings = config.load(args.text(parsed, "config"))
	local workers = args.integer(parsed, "workers", settings.workers, 1, 8)
	local timeout = args.integer(parsed, "timeout", settings.timeout, 10, 86400)
	local grep = args.text(parsed, "grep")
	local executable = studio.find(args.text(parsed, "studio") or settings.studio)
	local specs = discover.specs(settings.specs, parsed.positional)
	if #specs == 0 then
		fail(`no spec files (*.e2e.luau) in {settings.specs} match`)
	end

	local started = os.clock()
	print(`Building the test place from {settings.project}...`)
	local built = place.build(settings.project, settings.specs, settings.runtime)
	workers = math.min(workers, #specs)
	print(
		`Running {#specs} spec file{if #specs == 1 then "" else "s"} with {workers} Studio instance{if workers == 1
			then ""
			else "s"} (runtime: {built.runtimeFrom})\n`
	)

	-- Each worker has its own copy of the place: Studio locks a place file while it has it open.
	local results: { report.FileResult } = {}
	local queue = table.clone(specs)
	local remaining = workers
	for worker = 1, workers do
		local placeFile = paths.join(place.WORK, `worker-{worker}.rbxl`)
		fs.writeFile(placeFile, fs.readFile(built.file))
		task.spawn(function()
			while #queue > 0 do
				local spec = table.remove(queue, 1) :: discover.SpecFile
				local name = string.gsub(spec.file, "[^%w]+", "-")
				local bootFile = paths.join(place.WORK, `boot-{name}.luau`)
				local logFile = paths.join(place.WORK, `log-{name}.txt`)
				fs.writeFile(bootFile, boot.script({ file = spec.file, path = spec.path, grep = grep }))
				local fileStarted = os.clock()
				local outcome = studio.run(executable, placeFile, bootFile, logFile, timeout)
				local found = boot.results(outcome.log)
				if parsed.flags.keep then
					fs.writeFile(logFile, outcome.log)
				end
				local result: report.FileResult = found[1]
					or {
						file = spec.file,
						tests = {},
						seconds = os.clock() - fileStarted,
						error = if outcome.timedOut
							then `timed out after {timeout}s (raise timeout in playthrough.toml or --timeout)`
							else `Studio exited (code {outcome.code}) without a result; run with --keep and read {logFile}`,
					}
				result.file = spec.file
				table.insert(results, result)
				print(report.fileLine(result))
				if not parsed.flags.keep then
					pcall(fs.removeFile, bootFile)
					pcall(fs.removeFile, logFile)
				end
			end
			remaining -= 1
		end)
	end
	while remaining > 0 do
		task.wait(0.2)
	end

	table.sort(results, function(a, b)
		return a.file < b.file
	end)
	print(report.summary(results, os.clock() - started))
	local junit = args.text(parsed, "junit")
	if junit then
		fs.writeFile(junit, report.junit(results))
	end
	local json = args.text(parsed, "json")
	if json then
		fs.writeFile(json, serde.encode("json", results, true))
	end
	local totals = report.totals(results)
	return if totals.failed > 0 or totals.broken > 0 then 1 else 0
end

local function main(list: { string }): number
	local parsed = args.parse(list)
	if parsed.flags.version then
		print(`playthrough {VERSION}`)
		return 0
	end
	local command = parsed.command
	if parsed.flags.help or command == "" or command == "help" then
		print(HELP)
		return 0
	elseif command == "run" then
		return run(parsed)
	elseif command == "init" then
		init()
		return 0
	elseif command == "doctor" then
		return doctor(parsed)
	end
	return fail(`unknown command {string.format("%q", command)} (see playthrough help)`)
end

local ok, code = pcall(main, process.args)
if not ok then
	fail(tostring(code))
end
process.exit(code)
