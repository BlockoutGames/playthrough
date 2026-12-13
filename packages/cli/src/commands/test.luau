--!strict
-- playthrough test: the unit specs (*.spec.luau, and Jest-Lua's *.spec.lua and *.test.lua(u))
-- in Lune, with no Studio.

local Protocol = require("../../../runtime/src/Shared/Protocol")
local args = require("../util/args")
local coverageReport = require("../coverage/report")
local config = require("../project/config")
local discover = require("../project/discover")
local document = require("../report/document")
local embedded = require("../embedded")
local instances = require("../unit/instances")
local outputs = require("../report/outputs")
local prepare = require("../coverage/prepare")
local selection = require("../project/selection")
local site = require("../report/site")
local snapshots = require("../project/snapshots")
local terminal = require("../report/terminal")
local unit = require("../unit/run")

return {
	name = "test",
	usage = "test [filters...]",
	summary = "Run the unit specs (*.spec.luau, Jest-Lua's too) in Lune, no Studio needed",
	options = { "grep", "test", "last-failed", "junit", "json", "config", "coverage", "report", "update-snapshots" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local specs = discover.specs(settings.unit, parsed.positional, "unit")
		if #specs == 0 then
			error(`no spec files (*.spec.luau, *.test.luau) in {settings.unit} match`, 0)
		end
		local reportFolder = args.text(parsed, "report") or settings.report
		local chosen = selection.choose(
			specs,
			args.text(parsed, "test"),
			parsed.flags["last-failed"] == true,
			site.runs(reportFolder).unit
		)
		if chosen.empty then
			print(chosen.empty)
			return 0
		end
		specs = chosen.specs
		local started = os.clock()
		local measuring = parsed.flags.coverage == true
		local prepared: prepare.Prepared = if measuring then prepare.files(settings.coverage) else {}
		local replace = {}
		for file, result in prepared do
			replace[file] = result.source
		end
		local tree, treeProblem = instances.fromProject(settings.project, settings.builder)
		local globals = {}
		local results = unit.run(specs, {
			tree = tree,
			treeProblem = treeProblem,
			runtime = settings.runtime,
			runtimeFiles = embedded.runtime,
			grep = args.text(parsed, "grep"),
			names = chosen.names,
			replace = replace,
			globals = globals,
			updateSnapshots = parsed.flags["update-snapshots"] == true,
			ci = snapshots.ci(),
		}, function(result)
			print(terminal.fileLine(result))
		end)
		local elapsed = os.clock() - started
		local updating = parsed.flags["update-snapshots"] == true
		local snapshotLine = snapshots.summary(snapshots.save(results, updating), updating)
		local code = outputs.finish(results, parsed, elapsed, "unit")
		if snapshotLine then
			print(snapshotLine)
		end
		local hits: Protocol.Coverage = globals[Protocol.COVERAGE_GLOBAL] or {}
		local coverageIndex: string? = nil
		if measuring then
			local met, index = coverageReport.write(prepared, hits, settings, reportFolder, "unit")
			coverageIndex = index
			if not met and code == 0 then
				code = 1
			end
		end
		local doc = document.new(
			"unit",
			results,
			elapsed,
			if measuring then prepared else nil,
			hits,
			settings.coverageThreshold
		)
		doc.coverageSite = coverageIndex
		local index = site.write(reportFolder, doc)
		print(`\n  Report: {index} (open it with playthrough show-report)`)
		return code
	end,
}
