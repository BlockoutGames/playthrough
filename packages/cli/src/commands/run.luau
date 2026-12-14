--!strict
-- playthrough run: the end-to-end level alone (levels/e2e.luau): each *.e2e.luau file in its own
-- test session with its players. `playthrough test --e2e` runs the same.

local args = require("../util/args")
local common = require("../levels/common")
local config = require("../config/config")
local e2e = require("../levels/e2e")
local opener = require("../util/opener")
local outputs = require("../output/outputs")

return {
	name = "run",
	usage = "run [filters...]",
	summary = "Run the end-to-end specs (*.e2e.luau) in Roblox Studio",
	options = {
		"grep",
		"grep-invert",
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
		"headed",
		"coverage",
		"no-coverage",
		"trace",
		"report",
		"update-snapshots",
	},
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		outputs.configure(settings)
		local reportFolder = args.text(parsed, "report") or settings.report.folder
		local picked = common.pick(common.E2E, parsed, settings, reportFolder)
		if picked.none then
			error(picked.none, 0)
		elseif picked.skip then
			print(picked.skip)
			return 0
		end
		local code, index = e2e.run(parsed, settings, picked)
		print(`\n  Report: {index} (open it with playthrough show-report)`)
		opener.report(index, settings.report.open, code ~= 0)
		return code
	end,
}
