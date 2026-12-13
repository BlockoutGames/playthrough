--!strict
-- playthrough run: builds the test place, then runs each end-to-end spec file (*.e2e.luau) in its
-- own Studio session, several side by side with --workers, and reports as each file finishes.

local fs = require("@lune/fs")
local task = require("@lune/task")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local args = require("../util/args")
local boot = require("../studio/boot")
local config = require("../project/config")
local coverageReport = require("../coverage/report")
local discover = require("../project/discover")
local outputs = require("../report/outputs")
local paths = require("../util/paths")
local place = require("../project/place")
local prepare = require("../coverage/prepare")
local studio = require("../studio/studio")
local terminal = require("../report/terminal")

return {
	name = "run",
	usage = "run [filters...]",
	summary = "Run the end-to-end specs (*.e2e.luau) in Roblox Studio",
	options = { "grep", "workers", "timeout", "junit", "json", "studio", "config", "keep", "coverage" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local workers = args.integer(parsed, "workers", settings.workers, 1, 8)
		local timeout = args.integer(parsed, "timeout", settings.timeout, 10, 86400)
		local grep = args.text(parsed, "grep")
		local executable = studio.find(args.text(parsed, "studio") or settings.studio)
		local specs = discover.specs(settings.specs, parsed.positional)
		if #specs == 0 then
			error(`no spec files (*.e2e.luau) in {settings.specs} match`, 0)
		end

		local started = os.clock()
		print(`Building the test place from {settings.project}...`)
		local measuring = parsed.flags.coverage == true
		local prepared: prepare.Prepared = if measuring then prepare.files(settings.coverage) else {}
		local replace: { [string]: string }? = nil
		if measuring then
			local sources = {}
			for file, result in prepared do
				sources[file] = result.source
			end
			replace = sources
		end
		local built = place.build(settings.project, settings.builder, settings.specs, settings.runtime, replace)
		if measuring then
			print(`Measuring coverage in {built.instrumented} script{if built.instrumented == 1 then "" else "s"}`)
		end
		workers = math.min(workers, #specs)
		print(
			`Running {#specs} spec file{if #specs == 1 then "" else "s"} with {workers} Studio instance{if workers
					== 1
				then ""
				else "s"} (runtime: {built.runtimeFrom})\n`
		)

		-- Each worker has its own copy of the place: Studio locks a place file while it has it open.
		local results: { terminal.FileResult } = {}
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
					fs.writeFile(
						bootFile,
						boot.script({ file = spec.file, path = spec.path, grep = grep, coverage = measuring })
					)
					local fileStarted = os.clock()
					local outcome = studio.run(executable, placeFile, bootFile, logFile, timeout)
					local found = boot.results(outcome.log)
					if parsed.flags.keep then
						fs.writeFile(logFile, outcome.log)
					end
					local result: terminal.FileResult = found[1]
						or {
							file = spec.file,
							tests = {},
							seconds = os.clock() - fileStarted,
							logs = {},
							error = if outcome.timedOut
								then `timed out after {timeout}s (raise timeout in playthrough.toml or --timeout)`
								else `Studio exited (code {outcome.code}) without a result; run with --keep and read {logFile}`,
						}
					result.file = spec.file
					table.insert(results, result)
					print(terminal.fileLine(result))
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

		local code = outputs.finish(results, parsed, os.clock() - started, "end-to-end")
		if measuring then
			local hits: Protocol.Coverage = {}
			for _, result in results do
				if result.coverage then
					Protocol.mergeCoverage(hits, result.coverage)
				end
			end
			if not coverageReport.write(prepared, hits, settings) and code == 0 then
				code = 1
			end
		end
		return code
	end,
}
