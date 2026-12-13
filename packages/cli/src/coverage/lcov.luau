--!strict
-- The lcov tracefile format (lcov.info): read by Codecov, Coveralls, SonarQube, editors' coverage
-- gutters and `genhtml`. Line coverage only.

local summary = require("./summary")

local lcov = {}

function lcov.write(result: summary.Summary): string
	local out = {}
	for _, file in result.files do
		table.insert(out, "TN:")
		table.insert(out, `SF:{file.file}`)
		for _, line in file.lines do
			table.insert(out, `DA:{line},{file.hits[line] or 0}`)
		end
		table.insert(out, `LF:{file.total}`)
		table.insert(out, `LH:{file.covered}`)
		table.insert(out, "end_of_record")
	end
	return table.concat(out, "\n") .. "\n"
end

return lcov
