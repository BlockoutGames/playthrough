--!strict
-- The lcov tracefile format (lcov.info): read by Codecov, Coveralls, SonarQube, editors' coverage
-- gutters and `genhtml`. Lines, functions and branches.

local summary = require("../summary")

local lcov = {}

function lcov.write(result: summary.Summary): string
	local out = {}
	for _, file in result.files do
		table.insert(out, "TN:")
		table.insert(out, `SF:{file.file}`)
		-- A name can repeat (two anonymous functions); lcov keys FNDA by name, so add the line.
		local names = {}
		for _, entry in file.functions do
			local name = `{entry.name}:{entry.line}`
			table.insert(names, name)
			table.insert(out, `FN:{entry.line},{name}`)
		end
		for index, entry in file.functions do
			table.insert(out, `FNDA:{entry.calls},{names[index]}`)
		end
		if #file.functions > 0 then
			table.insert(out, `FNF:{#file.functions}`)
			table.insert(out, `FNH:{file.functionsCovered}`)
		end
		for _, branch in file.branches do
			-- "-": the `if` itself never ran, so neither arm had the chance.
			local ran = (file.hits[branch.line] or 0) > 0
			table.insert(out, `BRDA:{branch.line},{branch.block},{branch.arm},{if ran then branch.taken else "-"}`)
		end
		if #file.branches > 0 then
			table.insert(out, `BRF:{#file.branches}`)
			table.insert(out, `BRH:{file.branchesCovered}`)
		end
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
