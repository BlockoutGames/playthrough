--!strict
-- Coverage in the formats other tools read, written beside lcov.info:
--   cobertura.xml          GitLab, Azure DevOps, Jenkins and most CI coverage widgets
--   coverage-summary.json  Istanbul's json-summary: badges and bots that read totals per file

local serde = require("@lune/serde")
local summary = require("./summary")

local formats = {}

local function escape(text: string): string
	return (
		string.gsub(text, '[<>&"]', {
			["<"] = "&lt;",
			[">"] = "&gt;",
			["&"] = "&amp;",
			['"'] = "&quot;",
		})
	)
end

local function rate(covered: number, total: number): string
	return string.format("%.4f", if total == 0 then 1 else covered / total)
end

local function armsByLine(file: summary.FileSummary): { [number]: { taken: number, total: number } }
	local byLine: { [number]: { taken: number, total: number } } = {}
	for _, branch in file.branches do
		local entry = byLine[branch.line] or { taken = 0, total = 0 }
		entry.total += 1
		if branch.taken > 0 then
			entry.taken += 1
		end
		byLine[branch.line] = entry
	end
	return byLine
end

function formats.cobertura(result: summary.Summary, timestamp: number): string
	local packages: { [string]: { summary.FileSummary } } = {}
	local order = {}
	for _, file in result.files do
		local folder = string.match(file.file, "^(.*)/[^/]+$") or "."
		if not packages[folder] then
			packages[folder] = {}
			table.insert(order, folder)
		end
		table.insert(packages[folder], file)
	end
	table.sort(order)
	local out = {
		'<?xml version="1.0" ?>',
		'<!DOCTYPE coverage SYSTEM "http://cobertura.sourceforge.net/xml/coverage-04.dtd">',
		`<coverage line-rate="{rate(result.covered, result.total)}" branch-rate="{rate(
			result.branchesCovered,
			result.branchesTotal
		)}" lines-covered="{result.covered}" lines-valid="{result.total}" branches-covered="{result.branchesCovered}" branches-valid="{result.branchesTotal}" complexity="0" version="playthrough" timestamp="{timestamp * 1000}">`,
		"<sources><source>.</source></sources>",
		"<packages>",
	}
	for _, folder in order do
		local covered, total, branchesCovered, branchesTotal = 0, 0, 0, 0
		for _, file in packages[folder] do
			covered += file.covered
			total += file.total
			branchesCovered += file.branchesCovered
			branchesTotal += #file.branches
		end
		table.insert(
			out,
			`<package name="{escape((string.gsub(folder, "/", ".")))}" line-rate="{rate(covered, total)}" branch-rate="{rate(
				branchesCovered,
				branchesTotal
			)}" complexity="0"><classes>`
		)
		for _, file in packages[folder] do
			local name = string.match(file.file, "([^/]+)$") or file.file
			name = string.gsub(name, "%.luau?$", "")
			table.insert(
				out,
				`<class name="{escape(name)}" filename="{escape(file.file)}" line-rate="{rate(file.covered, file.total)}" branch-rate="{rate(
					file.branchesCovered,
					#file.branches
				)}" complexity="0"><methods>`
			)
			for _, fn in file.functions do
				table.insert(
					out,
					`<method name="{escape(fn.name)}" signature="" line-rate="{if fn.calls > 0 then 1 else 0}" branch-rate="1"><lines><line number="{fn.line}" hits="{fn.calls}"/></lines></method>`
				)
			end
			table.insert(out, "</methods><lines>")
			local arms = armsByLine(file)
			for _, line in file.lines do
				local hits = file.hits[line] or 0
				local arm = arms[line]
				if arm then
					table.insert(
						out,
						`<line number="{line}" hits="{hits}" branch="true" condition-coverage="{math.floor(
							arm.taken / arm.total * 100
						)}% ({arm.taken}/{arm.total})"/>`
					)
				else
					table.insert(out, `<line number="{line}" hits="{hits}" branch="false"/>`)
				end
			end
			table.insert(out, "</lines></class>")
		end
		table.insert(out, "</classes></package>")
	end
	table.insert(out, "</packages></coverage>")
	return table.concat(out, "\n")
end

local function metric(covered: number, total: number): { [string]: number }
	-- Istanbul gives an empty measure 100%: nothing in it went unrun.
	local pct = if total == 0 then 100 else math.floor(covered / total * 10000) / 100
	return { total = total, covered = covered, skipped = 0, pct = pct }
end

function formats.istanbul(result: summary.Summary): string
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

return formats
