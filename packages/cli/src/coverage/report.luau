--!strict
-- The end of a run with --coverage: the table in the terminal; the coverage report (a site of
-- pages, with lcov.info, cobertura.xml, coverage-summary.json and summary.md beside it) in the
-- coverage folder inside the HTML report, or in coverageDir; the job summary inside GitHub
-- Actions; and whether the total reached the threshold.

local fs = require("@lune/fs")
local github = require("../report/github")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local formats = require("./formats")
local lcov = require("./lcov")
local paths = require("../util/paths")
local prepare = require("./prepare")
local reportSite = require("../report/site")
local site = require("./site")
local summary = require("./summary")

local report = {}

export type Settings = { coverageDir: string?, coverageThreshold: number }

-- Where the coverage report goes: coverageDir, else the coverage folder of the HTML report.
function report.folder(settings: Settings, reportFolder: string): string
	return settings.coverageDir or paths.join(reportFolder, "coverage")
end

-- Writes the coverage report for `result` and returns its index page relative to the HTML report
-- folder, for the report's Coverage tab to open.
function report.files(
	result: summary.Summary,
	settings: Settings,
	reportFolder: string,
	kind: string,
	at: number,
	source: (file: string) -> string?
): string
	local folder = report.folder(settings, reportFolder)
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
	local now, previous = site.write(result, {
		folder = folder,
		project = reportSite.project(),
		kind = kind,
		at = at,
		threshold = settings.coverageThreshold,
		report = paths.relative(folder, paths.join(reportFolder, "index.html")),
		source = source,
	})
	local markdown = summary.markdown(result) .. site.changes(now, previous)
	fs.writeFile(paths.join(folder, "lcov.info"), lcov.write(result))
	fs.writeFile(paths.join(folder, "cobertura.xml"), formats.cobertura(result, at))
	fs.writeFile(paths.join(folder, "coverage-summary.json"), formats.istanbul(result))
	fs.writeFile(paths.join(folder, "summary.md"), markdown)
	if github.active() then
		github.appendSummary(markdown)
	end
	return paths.relative(reportFolder, paths.join(folder, "index.html"))
end

-- Reports a run's coverage. Returns whether the threshold was met, and the coverage report's
-- index relative to the HTML report folder.
function report.write(
	prepared: prepare.Prepared,
	hits: Protocol.Coverage,
	settings: Settings,
	reportFolder: string,
	kind: string
): (boolean, string)
	local result = summary.build(prepare.lines(prepared), hits, prepare.functions(prepared), prepare.branches(prepared))
	print("\nCoverage")
	print(summary.table(result))
	local index = report.files(result, settings, reportFolder, kind, os.time(), function(file)
		return if fs.isFile(file) then fs.readFile(file) else nil
	end)
	print(`\n  Coverage report: {paths.join(report.folder(settings, reportFolder), "index.html")}`)
	if result.percent + 1e-9 < settings.coverageThreshold then
		print(
			`  Coverage {string.format("%.1f", result.percent)}% is below the threshold of {settings.coverageThreshold}% (coverageThreshold in playthrough.toml)`
		)
		return false, index
	end
	return true, index
end

return report
