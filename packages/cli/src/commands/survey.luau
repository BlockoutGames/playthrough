--!strict
-- playthrough survey: what the game has (remotes, prompts, the interface on join, DataStores,
-- modules, tools, spawns), found by one Studio session with one player (survey/survey.luau).
-- --write writes specs from it (survey/specs.luau); --dry-run says what --write would do;
-- --cached reuses the last survey instead of starting Studio. --json <file> writes it as JSON;
-- --json - prints only the JSON, with what would be printed going to stderr. --targets makes that
-- JSON what e2e specs can reach (survey/targets.luau), for the VS Code extension.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local args = require("../util/args")
local config = require("../config/config")
local specs = require("../survey/specs")
local studio = require("../studio/studio")
local survey = require("../survey/survey")
local targets = require("../survey/targets")

return {
	name = "survey",
	usage = "survey",
	summary = "List what the game has, by playing it; --write writes specs from it",
	options = { "json", "targets", "write", "dry-run", "cached", "studio", "config", "keep", "headed" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local jsonFile = args.text(parsed, "json")
		local say: (string) -> () = if jsonFile == "-"
			then function(text: string)
				stdio.ewrite(text .. "\n")
			end
			else print
		local found: survey.Survey
		if parsed.flags.cached then
			local saved = survey.load(settings)
			if not saved then
				error(`no saved survey at {survey.file(settings)}; run playthrough survey first`, 0)
			end
			found = saved
		else
			found = survey.run(settings, {
				executable = studio.find(args.text(parsed, "studio") or settings.studio.path),
				headed = parsed.flags.headed == true or settings.studio.headed,
				keepLogs = parsed.flags.keep == true or settings.studio.keepLogs,
				say = say,
			})
		end
		local output: any = if parsed.flags.targets then targets.build(found) else found
		if jsonFile == "-" then
			print(serde.encode("json", output))
		elseif jsonFile then
			fs.writeFile(jsonFile, serde.encode("json", output, true))
		end
		say(survey.text(found))
		say(`\nSurvey: {survey.file(settings)}`)
		if parsed.flags.write or parsed.flags["dry-run"] then
			local dryRun = parsed.flags["dry-run"] == true
			say(if dryRun then "\nWould write:" else "\nSpecs:")
			for _, written in specs.write(specs.plan(found, settings), dryRun) do
				say(`  {written.status}  {written.file}{if written.reason then ` ({written.reason})` else ""}`)
			end
		end
		return 0
	end,
}
