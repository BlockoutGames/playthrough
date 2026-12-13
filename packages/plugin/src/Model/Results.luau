--!strict
-- What a run's results mean, apart from how they are shown: each test's state, how many failed,
-- and what "Rerun failed" runs. Pure, so it is tested in Lune.

local Types = require("./Types")

local Results = {}

-- A test that passed only on a retry shows as flaky.
function Results.state(test: Types.Test): string
	return if test.flaky then "flaky" else test.status
end

-- The failed tests in a result; a file that did not run counts as one.
function Results.failures(result: Types.Result): number
	if result.error then
		return 1
	end
	local count = 0
	for _, test in result.tests do
		if test.status == "failed" then
			count += 1
		end
	end
	return count
end

-- How many of a result's tests are in each state.
function Results.counts(result: Types.Result): { [string]: number }
	local counts = { passed = 0, failed = 0, skipped = 0, flaky = 0 }
	for _, test in result.tests do
		local state = Results.state(test)
		counts[state] = (counts[state] or 0) + 1
	end
	return counts
end

-- What "Rerun failed" runs from the last results (by file): each file that did not run, whole,
-- and each file with failed tests, only those (`names`, by file).
function Results.failed(
	specs: { Types.Spec },
	last: { [string]: Types.Result }
): ({ Types.Spec }, { [string]: { string } })
	local chosen, names = {}, {}
	for _, spec in specs do
		local result = last[spec.file]
		if result and result.error then
			table.insert(chosen, spec)
		elseif result then
			local failedNames = {}
			for _, test in result.tests do
				if test.status == "failed" then
					table.insert(failedNames, test.name)
				end
			end
			if #failedNames > 0 then
				table.insert(chosen, spec)
				names[spec.file] = failedNames
			end
		end
	end
	return chosen, names
end

-- A failed test's error and log lines: the text its script locations are found in.
function Results.failureText(test: Types.Test): string
	local text = tostring(test.error or "")
	if test.logs then
		for _, entry in test.logs do
			text ..= "\n" .. tostring(entry.message)
		end
	end
	return text
end

return Results
