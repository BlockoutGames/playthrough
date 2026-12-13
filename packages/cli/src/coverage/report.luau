--!strict
-- The end of a run with --coverage: the table in the terminal; the coverage files [coverage]
-- formats asks for (a site of pages, lcov.info, cobertura.xml, coverage-summary.json, summary.md)
-- in the coverage folder inside the report, or [coverage] folder; the job summary inside GitHub
-- Actions; and whether the run reached the [coverage] minimums.

local fs = require("@lune/fs")
local github = require("../output/github")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local config = require("../config/config")
local cobertura = require("./formats/cobertura")
local istanbul = require("./formats/istanbul")
local lcov = require("./formats/lcov")
local paths = require("../util/paths")
local prepare = require("./prepare")
local reportSite = require("../report/site")
local site = require("./site")
local summary = require("./summary")

local report = {}

export type Settings = config.Coverage

-- Where the coverage report goes: [coverage] folder, else the coverage folder of the report.
function report.folder(settings: Settings, reportFolder: string): string
	return settings.folder or paths.join(reportFolder, "coverage")
end

-- Writes the coverage files [coverage] formats asks for and returns the site's index page
-- relative to the report folder, for the report's Coverage tab, or nil without the html site.
function report.files(
	result: summary.Summary,
	settings: Settings,
	reportFolder: string,
	kind: string,
	at: number,
	source: (file: string) -> string?,
	title: string?
): string?
	local folder = report.folder(settings, reportFolder)
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
	local function wants(format: string): boolean
		return table.find(settings.formats, format) ~= nil
	end
	local markdown = summary.markdown(result)
	local index = nil
	if wants("html") then
		local now, previous = site.write(result, {
			folder = folder,
			project = title or reportSite.project(),
			kind = kind,
			at = at,
			threshold = settings.lines,
			keep = settings.history,
			watermarks = settings.watermarks,
			report = paths.relative(folder, paths.join(reportFolder, "index.html")),
			source = source,
		})
		markdown ..= site.changes(now, previous)
		index = paths.relative(reportFolder, paths.join(folder, "index.html"))
	end
	if wants("lcov") then
		fs.writeFile(paths.join(folder, "lcov.info"), lcov.write(result))
	end
	if wants("cobertura") then
		fs.writeFile(paths.join(folder, "cobertura.xml"), cobertura.write(result, at))
	end
	if wants("istanbul") then
		fs.writeFile(paths.join(folder, "coverage-summary.json"), istanbul.write(result))
	end
	if wants("markdown") then
		fs.writeFile(paths.join(folder, "summary.md"), markdown)
	end
	if github.active() then
		github.appendSummary(markdown)
	end
	return index
end

local function percent(covered: number, total: number): number
	return if total == 0 then 100 else covered / total * 100
end

-- The [coverage] minimums `result` misses, each as a line to print.
function report.missed(result: summary.Summary, settings: Settings): { string }
	local problems = {}
	local function check(name: string, value: number, minimum: number, setting: string)
		if minimum > 0 and value + 1e-9 < minimum then
			table.insert(
				problems,
				`{name} {string.format("%.1f", value)}% is below {minimum}% ([coverage] {setting} in playthrough.toml)`
			)
		end
	end
	check("Line coverage", result.percent, settings.lines, "lines")
	check("Function coverage", percent(result.functionsCovered, result.functionsTotal), settings.functions, "functions")
	check("Branch coverage", percent(result.branchesCovered, result.branchesTotal), settings.branches, "branches")
	if settings.perFile > 0 then
		for _, file in result.files do
			check(file.file, file.percent, settings.perFile, "perFile")
		end
	end
	return problems
end

-- Reports a run's coverage. Returns whether every minimum was met, and the coverage site's
-- index relative to the report folder (nil without the html site).
function report.write(
	prepared: prepare.Prepared,
	hits: Protocol.Coverage,
	settings: Settings,
	reportFolder: string,
	kind: string,
	title: string?
): (boolean, string?)
	local result = summary.build(prepare.lines(prepared), hits, prepare.functions(prepared), prepare.branches(prepared))
	print("\nCoverage")
	print(summary.table(result))
	local index = report.files(result, settings, reportFolder, kind, os.time(), function(file)
		return if fs.isFile(file) then fs.readFile(file) else nil
	end, title)
	if index then
		print(`\n  Coverage report: {paths.join(report.folder(settings, reportFolder), "index.html")}`)
	end
	local problems = report.missed(result, settings)
	for _, problem in problems do
		print(`  {problem}`)
	end
	return #problems == 0, index
end

return report
