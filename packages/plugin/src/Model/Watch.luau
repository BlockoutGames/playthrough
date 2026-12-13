--!strict
-- What a batch of saved files means in watch mode: the spec files saved, whether the game's code
-- changed (then every spec runs, after Rojo syncs it), and whether a spec was added or removed
-- (then the list is read again). Pure, so it is tested in Lune.

local Types = require("./Types")

local Watch = {}

export type Plan = { touched: { Types.Spec }, codeChanged: boolean, relist: boolean }

-- The plan for `changes`, or nil when they hold nothing new since version `before`.
function Watch.plan(before: number, changes: Types.Changes, specs: { Types.Spec }): Plan?
	if changes.version < before or #changes.files == 0 then
		return nil
	end
	local plan: Plan = { touched = {}, codeChanged = false, relist = false }
	for _, file in changes.files do
		local isSpec = false
		for _, spec in specs do
			if spec.file == file then
				table.insert(plan.touched, spec)
				isSpec = true
			end
		end
		if not isSpec and string.match(file, "%.luau?$") then
			plan.codeChanged = true
		end
		if not isSpec and string.match(file, "%.e2e%.luau$") then
			plan.relist = true
		end
	end
	return plan
end

return Watch
