--!strict
-- playthrough run: builds the test place, then runs each end-to-end spec file (*.e2e.luau) in its
-- own Studio session, several side by side with --workers, and reports as each file finishes.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local task = require("@lune/task")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local args = require("../util/args")
local changed = require("../project/changed")
local attempts = require("../report/attempts")
local boot = require("../studio/boot")
local config = require("../project/config")
local coverageReport = require("../coverage/report")
local discover = require("../project/discover")
local document = require("../report/document")
local environment = require("../report/environment")
local outputs = require("../report/outputs")
local opener = require("../util/opener")
local paths = require("../util/paths")
local place = require("../project/place")
local prepare = require("../coverage/prepare")
local selection = require("../project/selection")
local site = require("../report/site")
local snapshots = require("../project/snapshots")
local studio = require("../studio/studio")
local terminal = require("../report/terminal")
local traceReport = require("../report/trace")

local NETWORK_RESTORE = paths.join(place.WORK, "network-restore.json")

return {
	name = "run",
	usage = "run [filters...]",
	summary = "Run the end-to-end specs (*.e2e.luau) in Roblox Studio",
	options = {
		"grep",
		"test",
		"last-failed",
		"only-changed",
		"workers",
		"timeout",
		"shard",
		"retries",
		"junit",
		"json",
		"studio",
		"config",
		"keep",
		"coverage",
		"trace",
		"report",
		"update-snapshots",
	},
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		outputs.configure(settings)
		local workers = args.integer(parsed, "workers", settings.run.workers, 1, 8)
		local timeout = args.integer(parsed, "timeout", settings.run.timeout, 10, 86400)
		local retries = args.integer(parsed, "retries", settings.run.retries, 0, 5)
		local grep = args.text(parsed, "grep")
		local executable = studio.find(args.text(parsed, "studio") or settings.run.studio)
		local specs = discover.specs(settings.run.specs, parsed.positional, nil, settings.run.ignore)
		if #specs == 0 then
			error(`no spec files (*.e2e.luau) in {settings.run.specs} match`, 0)
		end
		local reportFolder = args.text(parsed, "report") or settings.report.folder
		local chosen = selection.choose(
			specs,
			args.text(parsed, "test"),
			parsed.flags["last-failed"] == true,
			site.runs(reportFolder)["end-to-end"]
		)
		if chosen.empty then
			print(chosen.empty)
			return 0
		end
		specs = chosen.specs
		local nothing
		specs, nothing = changed.apply(specs, parsed.flags["only-changed"])
		if nothing then
			print(nothing)
			return 0
		end
		local shard = args.text(parsed, "shard")
		if shard then
			specs = discover.shard(specs, shard)
			if #specs == 0 then
				-- More machines than files: this one has nothing to do, which is not a failure.
				print(`shard {shard} has no spec files`)
				return 0
			end
		end
		selection.refuseFocused(specs, settings.ci.forbidOnly and snapshots.ci())
		local seed
		specs, seed = selection.order(specs, settings.run.order, settings.run.seed)
		if seed then
			print(`Spec files in random order, seed {seed} (to repeat: PLAYTHROUGH_RUN_SEED={seed})`)
		end
		local keepLogs = parsed.flags.keep == true or settings.run.keepLogs

		local started = os.clock()
		print(`Building the test place from {settings.project}...`)
		local measuring = parsed.flags.coverage == true
		local prepared: prepare.Prepared = if measuring
			then prepare.files(settings.coverage.include, settings.coverage.exclude, settings.coverage.expressions)
			else {}
		local replace: { [string]: string }? = nil
		if measuring then
			local sources = {}
			for file, result in prepared do
				sources[file] = result.source
			end
			replace = sources
		end
		local built = place.build(settings.project, settings.builder, settings.run.specs, settings.runtime, replace)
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

		-- Network values a stopped run left applied in Studio (which keeps them across restarts):
		-- each launch puts them back first, until one says it did.
		local pending: { [string]: number }? = nil
		if fs.isFile(NETWORK_RESTORE) then
			local ok, decoded = pcall(serde.decode, "json" :: "json", fs.readFile(NETWORK_RESTORE))
			pending = if ok then decoded else nil
		end

		-- One run of one spec file in its own Studio session.
		local function attempt(spec: discover.SpecFile, placeFile: string): terminal.FileResult
			local saved, snapshotProblem = snapshots.read(spec.file)
			if not saved then
				return { file = spec.file, tests = {}, logs = {}, seconds = 0, error = snapshotProblem }
			end
			local name = string.gsub(spec.file, "[^%w]+", "-")
			local bootFile = paths.join(place.WORK, `boot-{name}.luau`)
			local logFile = paths.join(place.WORK, `log-{name}.txt`)
			fs.writeFile(
				bootFile,
				boot.script({
					file = spec.file,
					path = spec.path,
					grep = grep,
					names = if chosen.names then chosen.names[spec.file] else nil,
					coverage = measuring,
					trace = parsed.flags.trace == true or settings.run.trace == "on-failure",
					restoreNetwork = pending,
					snapshots = {
						saved = saved,
						update = parsed.flags["update-snapshots"] == true,
						ci = snapshots.ci(),
					},
				})
			)
			local fileStarted = os.clock()
			local outcome = studio.run(executable, placeFile, bootFile, logFile, timeout)
			if pending and boot.networkReset(outcome.log) then
				pending = nil
			end
			-- Kept as the first values seen: a later stopped run would only record these again.
			pending = pending or boot.unrestoredNetwork(outcome.log)
			if pending then
				fs.writeFile(NETWORK_RESTORE, serde.encode("json", pending))
			elseif fs.isFile(NETWORK_RESTORE) then
				fs.removeFile(NETWORK_RESTORE)
			end
			local found = boot.results(outcome.log)
			if keepLogs then
				fs.writeFile(logFile, outcome.log)
			end
			local result: terminal.FileResult = found[1]
				or {
					file = spec.file,
					tests = {},
					seconds = os.clock() - fileStarted,
					logs = {},
					error = if outcome.timedOut
						then `timed out after {timeout}s (raise [run] timeout in playthrough.toml, or --timeout)`
						else `Studio exited (code {outcome.code}) without a result; run with --keep and read {logFile}`,
				}
			result.file = spec.file
			if not keepLogs then
				pcall(fs.removeFile, bootFile)
				pcall(fs.removeFile, logFile)
			end
			return result
		end

		-- Each worker has its own copy of the place: Studio locks a place file while it has it open.
		local results: { terminal.FileResult } = {}
		local hits: Protocol.Coverage = {} -- from every attempt: a line run in any counts
		local queue = table.clone(specs)
		local remaining = workers
		for worker = 1, workers do
			local placeFile = paths.join(place.WORK, `worker-{worker}.rbxl`)
			fs.writeFile(placeFile, fs.readFile(built.file))
			task.spawn(function()
				while #queue > 0 do
					if settings.run.maxFailures > 0 and selection.failures(results) >= settings.run.maxFailures then
						if #queue > 0 then
							print(
								`  Stopped after {settings.run.maxFailures} failed tests ([run] maxFailures); {#queue} spec file(s) not run`
							)
						end
						table.clear(queue)
						break
					end
					local spec = table.remove(queue, 1) :: discover.SpecFile
					local tries: { terminal.FileResult } = {}
					repeat
						if #tries > 0 then
							print(terminal.retryLine(spec.file, #tries + 1, retries + 1))
						end
						local result = attempt(spec, placeFile)
						table.insert(tries, result)
						if result.coverage then
							Protocol.mergeCoverage(hits, result.coverage)
						end
					until not attempts.failed(result) or #tries > retries
					local result = attempts.combine(tries)
					table.insert(results, result)
					terminal.printFile(result)
				end
				remaining -= 1
			end)
		end
		while remaining > 0 do
			task.wait(0.2)
		end

		local elapsed = os.clock() - started
		local updating = parsed.flags["update-snapshots"] == true
		local snapshotLine = snapshots.summary(snapshots.save(results, updating), updating)
		local code = outputs.finish(results, parsed, elapsed, "end-to-end")
		if snapshotLine then
			print(snapshotLine)
		end
		-- Traces come from --trace or a spec's own trace option, so look for them either way.
		local page = traceReport.html(results)
		if page then
			fs.writeFile(traceReport.FILE, page)
			print(`\n  Trace of each failed test: {traceReport.FILE}`)
		end
		local coverageIndex: string? = nil
		if measuring then
			local met, index = coverageReport.write(
				prepared,
				hits,
				settings.coverage,
				reportFolder,
				"end-to-end",
				settings.report.title
			)
			coverageIndex = index
			if not met and code == 0 then
				code = 1
			end
		end
		local doc = document.new(
			"end-to-end",
			results,
			elapsed,
			if measuring then prepared else nil,
			hits,
			settings.coverage.lines
		)
		doc.coverageSite = coverageIndex
		if doc.environment then
			doc.environment.workers = workers
			doc.environment.retries = retries
			doc.environment.shard = shard
			doc.environment.filter = environment.filter(parsed.positional, grep, args.text(parsed, "test"))
		end
		local index = site.write(reportFolder, doc)
		print(`\n  Report: {index} (open it with playthrough show-report)`)
		opener.report(index, settings.report.open, code ~= 0)
		return code
	end,
}
