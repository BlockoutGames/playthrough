--!strict
-- Turns results into the terminal report (a line per test, then each failure with its spec
-- line, the failing client's screen and the game's errors), a JUnit XML file for CI, and the
-- raw JSON. Colour follows NO_COLOR and FORCE_COLOR.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local report = {}

export type LogEntry = { source: string, level: string, message: string, at: number }
export type TestResult = {
	name: string,
	status: string,
	seconds: number,
	error: string?,
	line: number?,
	snapshot: string?,
	steps: { { name: string, seconds: number } }?,
	logs: { LogEntry }?,
}
export type FileResult = {
	file: string,
	tests: { TestResult },
	error: string?,
	logs: { LogEntry }?,
	seconds: number,
}
export type Totals = { passed: number, failed: number, skipped: number, broken: number }

local useColor = process.env.NO_COLOR == nil
	and (process.env.FORCE_COLOR ~= nil or process.env.CI == nil or process.env.GITHUB_ACTIONS ~= nil)

local function paint(color: string, text: string): string
	if not useColor then
		return text
	end
	return stdio.color(color :: any) .. text .. stdio.color("reset")
end

local function dim(text: string): string
	if not useColor then
		return text
	end
	return stdio.style("dim") .. text .. stdio.style("reset")
end

local function seconds(value: number): string
	return string.format("%.1fs", value)
end

local function indent(text: string, by: string): string
	return by .. string.gsub(text, "\n", "\n" .. by)
end

function report.totals(results: { FileResult }): Totals
	local totals = { passed = 0, failed = 0, skipped = 0, broken = 0 }
	for _, file in results do
		if file.error then
			totals.broken += 1
		end
		for _, test in file.tests do
			if test.status == "passed" then
				totals.passed += 1
			elseif test.status == "failed" then
				totals.failed += 1
			else
				totals.skipped += 1
			end
		end
	end
	return totals
end

-- One line as a spec file finishes.
function report.fileLine(file: FileResult): string
	local lines = {}
	if file.error then
		table.insert(lines, `  {paint("red", "✗")} {file.file} {dim("(did not run)")}`)
	end
	for _, test in file.tests do
		local mark = if test.status == "passed"
			then paint("green", "✓")
			elseif test.status == "failed" then paint("red", "✗")
			else paint("yellow", "-")
		local name = if test.status == "skipped" then dim(test.name) else test.name
		table.insert(lines, `  {mark} {dim(file.file .. " ›")} {name} {dim(`({seconds(test.seconds)})`)}`)
	end
	return table.concat(lines, "\n")
end

local function errorsDuring(logs: { LogEntry }?): string?
	if not logs then
		return nil
	end
	local lines = {}
	for _, entry in logs do
		if entry.level == "error" then
			table.insert(lines, `[{entry.source}] {entry.message}`)
		end
	end
	if #lines == 0 then
		return nil
	end
	return table.concat(lines, "\n")
end

-- The failures in full, numbered, then the totals.
function report.summary(results: { FileResult }, elapsed: number): string
	local out = {}
	local number = 0
	for _, file in results do
		if file.error then
			number += 1
			table.insert(out, "")
			table.insert(out, paint("red", `  {number}) {file.file}`))
			table.insert(out, indent(file.error, "     "))
			local errors = errorsDuring(file.logs)
			if errors then
				table.insert(out, dim("     Game errors:"))
				table.insert(out, indent(errors, "       "))
			end
		end
		for _, test in file.tests do
			if test.status == "failed" then
				number += 1
				local where = if test.line then `{file.file}:{test.line}` else file.file
				table.insert(out, "")
				table.insert(out, paint("red", `  {number}) {where} › {test.name}`))
				table.insert(out, indent(test.error or "failed", "     "))
				if test.steps and #test.steps > 0 then
					local names = {}
					for _, step in test.steps do
						table.insert(names, `{step.name} ({seconds(step.seconds)})`)
					end
					table.insert(out, dim(`     Steps: {table.concat(names, " › ")}`))
				end
				if test.snapshot then
					table.insert(out, dim("     Screen:"))
					table.insert(out, dim(indent(test.snapshot, "       ")))
				end
				local errors = errorsDuring(test.logs)
				if errors then
					table.insert(out, dim("     Game errors during the test:"))
					table.insert(out, indent(errors, "       "))
				end
			end
		end
	end
	local totals = report.totals(results)
	local parts = { paint("green", `{totals.passed} passed`) }
	if totals.failed > 0 then
		table.insert(parts, paint("red", `{totals.failed} failed`))
	end
	if totals.broken > 0 then
		table.insert(
			parts,
			paint("red", `{totals.broken} spec file{if totals.broken == 1 then "" else "s"} did not run`)
		)
	end
	if totals.skipped > 0 then
		table.insert(parts, paint("yellow", `{totals.skipped} skipped`))
	end
	table.insert(out, "")
	table.insert(out, `  {table.concat(parts, ", ")} {dim(`({seconds(elapsed)})`)}`)
	return table.concat(out, "\n")
end

local function xml(text: string): string
	local escaped = string.gsub(text, "[&<>\"']", {
		["&"] = "&amp;",
		["<"] = "&lt;",
		[">"] = "&gt;",
		['"'] = "&quot;",
		["'"] = "&apos;",
	})
	-- XML 1.0 forbids most control characters; drop them.
	return (string.gsub(escaped, "[%z\1-\8\11\12\14-\31]", ""))
end

-- JUnit XML, the format CI systems read for test results.
function report.junit(results: { FileResult }): string
	local totals = report.totals(results)
	local out = {
		'<?xml version="1.0" encoding="UTF-8"?>',
		`<testsuites name="playthrough" tests="{totals.passed + totals.failed + totals.skipped}" failures="{totals.failed}" errors="{totals.broken}">`,
	}
	for _, file in results do
		local failures, skipped = 0, 0
		for _, test in file.tests do
			if test.status == "failed" then
				failures += 1
			elseif test.status == "skipped" then
				skipped += 1
			end
		end
		table.insert(
			out,
			`  <testsuite name="{xml(file.file)}" tests="{#file.tests}" failures="{failures}" skipped="{skipped}" errors="{if file.error
				then 1
				else 0}" time="{file.seconds}">`
		)
		if file.error then
			table.insert(out, `    <testcase name="(spec file)" classname="{xml(file.file)}" time="0">`)
			table.insert(out, `      <error message="{xml(file.error)}"/>`)
			table.insert(out, "    </testcase>")
		end
		for _, test in file.tests do
			table.insert(
				out,
				`    <testcase name="{xml(test.name)}" classname="{xml(file.file)}" time="{test.seconds}">`
			)
			if test.status == "failed" then
				local detail = test.error or "failed"
				if test.snapshot then
					detail ..= "\n\nScreen:\n" .. test.snapshot
				end
				table.insert(
					out,
					`      <failure message="{xml(string.match(detail, "^[^\n]*") or detail)}">{xml(detail)}</failure>`
				)
			elseif test.status == "skipped" then
				table.insert(out, "      <skipped/>")
			end
			table.insert(out, "    </testcase>")
		end
		table.insert(out, "  </testsuite>")
	end
	table.insert(out, "</testsuites>")
	return table.concat(out, "\n") .. "\n"
end

return report
