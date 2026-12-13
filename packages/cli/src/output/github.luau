--!strict
-- GitHub Actions: an error annotation on the spec line of each failure (shown in the pull
-- request's diff and the run's page), and a Markdown summary of the run (and its coverage) on the
-- job's page. On by itself inside GitHub Actions; nothing happens anywhere else.

local fs = require("@lune/fs")
local process = require("@lune/process")
local terminal = require("./terminal")

local github = {}

function github.active(): boolean
	return process.env.GITHUB_ACTIONS == "true"
end

-- Workflow commands end at a newline; their data and properties escape what would end them.
local function data(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "%%", "%%25"), "\r", "%%0D"), "\n", "%%0A"))
end

local function property(text: string): string
	return (string.gsub(string.gsub(data(text), ":", "%%3A"), ",", "%%2C"))
end

-- The annotation lines for every failure: one per failed test, one per file that did not run.
function github.annotations(results: { terminal.FileResult }): { string }
	local lines = {}
	for _, file in results do
		if file.error then
			table.insert(
				lines,
				`::error file={property(file.file)},title={property("Spec file did not run")}::{data(file.error)}`
			)
		end
		for _, test in file.tests do
			if test.status == "failed" then
				local where = if test.line then `,line={test.line}` else ""
				table.insert(
					lines,
					`::error file={property(file.file)}{where},title={property(test.name)}::{data(
						test.error or "failed"
					)}`
				)
			elseif test.flaky then
				table.insert(
					lines,
					`::warning file={property(file.file)},title={property("Flaky: " .. test.name)}::{data(
						`passed only when the file ran again (attempt {file.attempts or 2})`
					)}`
				)
			end
		end
	end
	return lines
end

local function cell(text: string): string
	return (string.gsub(string.gsub(text, "|", "\\|"), "\n", " "))
end

-- The run as Markdown: the totals, then a table of the tests that failed.
function github.summary(results: { terminal.FileResult }, elapsed: number, title: string): string
	local totals = terminal.totals(results)
	local ok = totals.failed == 0 and totals.broken == 0
	local lines = {
		`### {if ok then "✅" else "❌"} Playthrough: {title}`,
		"",
		`**{totals.passed}** passed{if totals.flaky > 0 then ` ({totals.flaky} flaky)` else ""} · **{totals.failed}** failed · **{totals.skipped}** skipped{if totals.broken
				> 0
			then ` · **{totals.broken}** spec files did not run`
			else ""} · {string.format("%.1f", elapsed)}s`,
	}
	local failures = {}
	for _, file in results do
		if file.error then
			table.insert(failures, `| \`{cell(file.file)}\` | did not run | {cell(file.error)} |`)
		end
		for _, test in file.tests do
			if test.status == "failed" then
				local where = if test.line then `{file.file}:{test.line}` else file.file
				local message = string.match(test.error or "failed", "^[^\n]*") or ""
				table.insert(failures, `| \`{cell(where)}\` | {cell(test.name)} | {cell(message)} |`)
			end
		end
	end
	if #failures > 0 then
		table.insert(lines, "")
		table.insert(lines, "| Where | Test | Error |")
		table.insert(lines, "| --- | --- | --- |")
		for _, line in failures do
			table.insert(lines, line)
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

-- Adds Markdown to the job's summary page (GITHUB_STEP_SUMMARY).
function github.appendSummary(markdown: string)
	local file = process.env.GITHUB_STEP_SUMMARY
	if file and file ~= "" then
		local existing = if fs.isFile(file) then fs.readFile(file) else ""
		fs.writeFile(file, existing .. markdown .. "\n")
	end
end

return github
