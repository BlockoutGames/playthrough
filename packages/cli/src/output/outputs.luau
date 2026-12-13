--!strict
-- What every run ends with: the summary, the report files the flags asked for, GitHub's
-- annotations and job summary inside GitHub Actions, and the exit code (0 when every test
-- passed, 1 when one failed or a spec file did not run). `title` names the run: "end-to-end".

local fs = require("@lune/fs")
local json = require("../util/json")
local args = require("../util/args")
local config = require("../config/config")
local site = require("../report/site")
local github = require("./github")
local junit = require("./junit")
local terminal = require("./terminal")

local outputs = {}

-- The settings of this run that decide what it writes: [terminal], [ci], [report].
local current: config.Config? = nil

function outputs.configure(settings: config.Config)
	current = settings
	terminal.configure(settings.terminal)
	site.configure(settings.report, settings.coverage)
end

function outputs.finish(results: { terminal.FileResult }, parsed: args.Parsed, elapsed: number, title: string): number
	table.sort(results, function(a, b)
		return a.file < b.file
	end)
	print(terminal.summary(results, elapsed))
	local junitFile = args.text(parsed, "junit") or (current and current.report.junit)
	if junitFile then
		fs.writeFile(junitFile, junit.write(results))
	end
	local jsonFile = args.text(parsed, "json") or (current and current.report.json)
	if jsonFile then
		fs.writeFile(jsonFile, json.encode(results, true))
	end
	if github.active() then
		if not current or current.ci.annotations then
			for _, line in github.annotations(results) do
				print(line)
			end
		end
		if not current or current.ci.summary then
			github.appendSummary(github.summary(results, elapsed, title))
		end
	end
	local totals = terminal.totals(results)
	return if totals.failed > 0 or totals.broken > 0 then 1 else 0
end

return outputs
