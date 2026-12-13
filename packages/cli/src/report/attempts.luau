--!strict
-- Retries (--retries): a spec file that failed runs again, and its attempts fold into one result.
-- The last attempt counts; a test that passes in it after failing (or after the file did not
-- run) in an earlier one is flaky: it passes, and the reports say so.

local Protocol = require("../../../runtime/src/Shared/Protocol")

local attempts = {}

-- Whether a file's result calls for another attempt.
function attempts.failed(result: Protocol.FileResult): boolean
	if result.error then
		return true
	end
	for _, test in result.tests do
		if test.status == "failed" then
			return true
		end
	end
	return false
end

function attempts.combine(all: { Protocol.FileResult }): Protocol.FileResult
	local last = all[#all]
	if #all == 1 then
		return last
	end
	local brokenBefore = false
	local failedBefore: { [string]: boolean } = {}
	for index = 1, #all - 1 do
		brokenBefore = brokenBefore or all[index].error ~= nil
		for _, test in all[index].tests do
			if test.status == "failed" then
				failedBefore[test.name] = true
			end
		end
	end
	for _, test in last.tests do
		if test.status == "passed" and (brokenBefore or failedBefore[test.name]) then
			test.flaky = true
		end
	end
	last.attempts = #all
	return last
end

return attempts
