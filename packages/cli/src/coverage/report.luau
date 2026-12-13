--!strict
-- The end of a run with --coverage: the table in the terminal, lcov.info and index.html in the
-- coverage folder, the job summary inside GitHub Actions, and whether the total reached the
-- threshold.

local fs = require("@lune/fs")
local github = require("../report/github")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local html = require("./html")
local lcov = require("./lcov")
local paths = require("../util/paths")
local prepare = require("./prepare")
local summary = require("./summary")

local report = {}

export type Settings = { coverageDir: string, coverageThreshold: number }

-- Reports and returns whether the threshold was met.
function report.write(prepared: prepare.Prepared, hits: Protocol.Coverage, settings: Settings): boolean
	local result = summary.build(prepare.lines(prepared), hits, prepare.functions(prepared), prepare.branches(prepared))
	print("\nCoverage")
	print(summary.table(result))
	if not fs.isDir(settings.coverageDir) then
		fs.writeDir(settings.coverageDir)
	end
	local lcovFile = paths.join(settings.coverageDir, "lcov.info")
	local htmlFile = paths.join(settings.coverageDir, "index.html")
	fs.writeFile(lcovFile, lcov.write(result))
	fs.writeFile(
		htmlFile,
		html.write(result, function(file)
			return if fs.isFile(file) then fs.readFile(file) else nil
		end)
	)
	print(`\n  Wrote {lcovFile} and {htmlFile}`)
	if github.active() then
		github.appendSummary(summary.markdown(result))
	end
	if result.percent + 1e-9 < settings.coverageThreshold then
		print(
			`  Coverage {string.format("%.1f", result.percent)}% is below the threshold of {settings.coverageThreshold}% (coverageThreshold in playthrough.toml)`
		)
		return false
	end
	return true
end

return report
