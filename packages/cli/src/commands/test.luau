--!strict
-- playthrough test: every level that has spec files, in order: unit (Lune), integration (one
-- Studio server, no players) and end-to-end (Studio sessions with players). --unit,
-- --integration and --e2e pick levels; each writes its kind into the one report.

local args = require("../util/args")
local common = require("../levels/common")
local config = require("../config/config")
local opener = require("../util/opener")
local outputs = require("../output/outputs")

type Runner = (parsed: args.Parsed, settings: config.Config, picked: common.Picked) -> (number, string)

local RUNNERS: { [string]: Runner } = {
	unit = require("../levels/unit").run,
	integration = require("../levels/integration").run,
	e2e = require("../levels/e2e").run,
}

return {
	name = "test",
	usage = "test [filters...]",
	summary = "Run every level: unit specs in Lune, then integration and end-to-end in Studio",
	options = {
		"unit",
		"integration",
		"e2e",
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
		local chosen: { common.Level } = {}
		for _, level in common.LEVELS do
			if parsed.flags[level.name] then
				table.insert(chosen, level)
			end
		end
		local named = #chosen > 0
		if not named then
			for _, level in common.LEVELS do
				if common.present(settings, level) then
					table.insert(chosen, level)
				end
			end
			if #chosen == 0 then
				error(
					`no spec files: unit and integration specs (*.spec.luau, *.test.luau) in {settings.unit.specs} and {settings.integration.specs}, end-to-end specs (*.e2e.luau) in {settings.run.specs}`,
					0
				)
			end
		end
		-- A run of unit specs alone reads as it always has; more levels, or Studio's, say which runs.
		local announce = #chosen > 1 or chosen[1] ~= common.UNIT
		local code, index, ran, nones = 0, nil, {}, {}
		for _, level in chosen do
			local picked = common.pick(level, parsed, settings, reportFolder)
			if picked.none then
				-- Asked for by name, or the only level: no match is an error, as it always was.
				if named or #chosen == 1 then
					error(picked.none, 0)
				end
				table.insert(nones, picked.none)
				continue
			end
			if announce then
				print(`\n{level.label} specs\n`)
			end
			if picked.skip then
				print(picked.skip)
				continue
			end
			local levelCode, levelIndex = RUNNERS[level.name](parsed, settings, picked)
			code = math.max(code, levelCode)
			index = levelIndex
			table.insert(ran, `{level.label}: {if levelCode == 0 then "passed" else "failed"}`)
		end
		if #ran == 0 and #nones > 0 and #nones == #chosen then
			error(table.concat(nones, "; "), 0)
		end
		if #ran > 1 then
			print(`\n  {table.concat(ran, " · ")}`)
		end
		if index then
			print(`\n  Report: {index} (open it with playthrough show-report)`)
			opener.report(index, settings.report.open, code ~= 0)
		end
		return code
	end,
}
