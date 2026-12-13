--!strict
-- JUnit XML, the format CI systems (GitHub, GitLab, Jenkins) read for test results.

local terminal = require("./terminal")

local junit = {}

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
function junit.write(results: { terminal.FileResult }): string
	local totals = terminal.totals(results)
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
		if file.kind then
			table.insert(out, `    <properties><property name="kind" value="{xml(file.kind)}"/></properties>`)
		end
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

return junit
