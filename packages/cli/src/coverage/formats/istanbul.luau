--!strict
-- Istanbul's json-summary (coverage-summary.json): badges and bots that read totals per file.

local serde = require("@lune/serde")
local summary = require("../summary")

local istanbul = {}

local function metric(covered: number, total: number): { [string]: number }
	-- Istanbul gives an empty measure 100%: nothing in it went unrun.
	local pct = if total == 0 then 100 else math.floor(covered / total * 10000) / 100
	return { total = total, covered = covered, skipped = 0, pct = pct }
end

function istanbul.write(result: summary.Summary): string
	local out: { [string]: any } = {
		total = {
			lines = metric(result.covered, result.total),
			statements = metric(result.covered, result.total),
			functions = metric(result.functionsCovered, result.functionsTotal),
			branches = metric(result.branchesCovered, result.branchesTotal),
		},
	}
	for _, file in result.files do
		out[file.file] = {
			lines = metric(file.covered, file.total),
			statements = metric(file.covered, file.total),
			functions = metric(file.functionsCovered, #file.functions),
			branches = metric(file.branchesCovered, #file.branches),
		}
	end
	return serde.encode("json", out, true)
end

return istanbul
