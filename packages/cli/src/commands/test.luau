--!strict
-- playthrough test: the unit specs (*.spec.luau) in Lune, with no Studio.

local Protocol = require("../../../runtime/src/Shared/Protocol")
local args = require("../util/args")
local coverageReport = require("../coverage/report")
local config = require("../project/config")
local discover = require("../project/discover")
local embedded = require("../embedded")
local outputs = require("../report/outputs")
local prepare = require("../coverage/prepare")
local terminal = require("../report/terminal")
local unit = require("../unit/run")

return {
	name = "test",
	usage = "test [filters...]",
	summary = "Run the unit specs (*.spec.luau) in Lune, no Studio needed",
	options = { "grep", "junit", "json", "config", "coverage" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local specs = discover.specs(settings.unit, parsed.positional, "unit")
		if #specs == 0 then
			error(`no spec files (*.spec.luau) in {settings.unit} match`, 0)
		end
		local started = os.clock()
		local measuring = parsed.flags.coverage == true
		local prepared: prepare.Prepared = if measuring then prepare.files(settings.coverage) else {}
		local replace = {}
		for file, result in prepared do
			replace[file] = result.source
		end
		local globals = {}
		local results = unit.run(specs, {
			runtime = settings.runtime,
			runtimeFiles = embedded.runtime,
			grep = args.text(parsed, "grep"),
			replace = replace,
			globals = globals,
		}, function(result)
			print(terminal.fileLine(result))
		end)
		local code = outputs.finish(results, parsed, os.clock() - started, "unit")
		if measuring then
			local hits: Protocol.Coverage = globals[Protocol.COVERAGE_GLOBAL] or {}
			if not coverageReport.write(prepared, hits, settings) and code == 0 then
				code = 1
			end
		end
		return code
	end,
}
