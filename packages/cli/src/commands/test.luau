--!strict
-- playthrough test: the unit specs (*.spec.luau, and Jest-Lua's *.spec.lua and *.test.lua(u))
-- in Lune, with no Studio.

local fs = require("@lune/fs")

local Protocol = require("../../../runtime/src/Shared/Protocol")
local args = require("../util/args")
local coverageReport = require("../coverage/report")
local config = require("../project/config")
local discover = require("../project/discover")
local document = require("../report/document")
local embedded = require("../embedded")
local instances = require("../unit/instances")
local outputs = require("../report/outputs")
local place = require("../project/place")
local prepare = require("../coverage/prepare")
local site = require("../report/site")
local terminal = require("../report/terminal")
local unit = require("../unit/run")

return {
	name = "test",
	usage = "test [filters...]",
	summary = "Run the unit specs (*.spec.luau, Jest-Lua's too) in Lune, no Studio needed",
	options = { "grep", "junit", "json", "config", "coverage", "report" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local specs = discover.specs(settings.unit, parsed.positional, "unit")
		if #specs == 0 then
			error(`no spec files (*.spec.luau, *.test.luau) in {settings.unit} match`, 0)
		end
		local started = os.clock()
		local measuring = parsed.flags.coverage == true
		local prepared: prepare.Prepared = if measuring then prepare.files(settings.coverage) else {}
		local replace = {}
		for file, result in prepared do
			replace[file] = result.source
		end
		-- The instance tree, for specs written for Roblox (require(script.Parent.Module)); a
		-- project with no builder installed still runs its path-based specs.
		local tree, treeProblem = nil, nil
		if fs.isFile(settings.project) then
			local made, map = pcall(place.sourcemap, settings.project, settings.builder)
			if made then
				tree = instances.new(map)
			else
				treeProblem = tostring(map)
			end
		else
			treeProblem = `there is no project file at {settings.project}`
		end
		local globals = {}
		local results = unit.run(specs, {
			tree = tree,
			treeProblem = treeProblem,
			runtime = settings.runtime,
			runtimeFiles = embedded.runtime,
			grep = args.text(parsed, "grep"),
			replace = replace,
			globals = globals,
		}, function(result)
			print(terminal.fileLine(result))
		end)
		local elapsed = os.clock() - started
		local code = outputs.finish(results, parsed, elapsed, "unit")
		local hits: Protocol.Coverage = globals[Protocol.COVERAGE_GLOBAL] or {}
		if measuring then
			if not coverageReport.write(prepared, hits, settings) and code == 0 then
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
		local index = site.write(args.text(parsed, "report") or settings.report, doc)
		print(`\n  Report: {index} (open it with playthrough show-report)`)
		return code
	end,
}
