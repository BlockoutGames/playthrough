--!strict
-- session:expectNoLeaks: a count of the instances in a game, grouped by parent and class, and
-- what grew between two counts. Instances are counted, not memory: a script cannot force a
-- garbage collection, so memory moves with the collector, but an instance left behind stays.

local Leaks = {}

export type Census = { [string]: number }
export type Growth = { total: number, grew: { { group: string, by: number } } }

-- Every instance this side may read, by "Parent.Path › ClassName". A service the script may not
-- read (CoreGui on a client) is left out.
function Leaks.census(root: Instance): Census
	local counts: Census = {}
	for _, child in root:GetChildren() do
		local ok, descendants = pcall(child.GetDescendants, child)
		if ok then
			for _, instance in descendants do
				local parent = instance.Parent
				local group = `{if parent then parent:GetFullName() else "?"} › {instance.ClassName}`
				counts[group] = (counts[group] or 0) + 1
			end
		end
	end
	return counts
end

-- How much each group grew from `before` to `after`, largest first; `total` is the net change.
function Leaks.compare(before: Census, after: Census): Growth
	local total = 0
	local grew = {}
	for group, count in after do
		local by = count - (before[group] or 0)
		total += by
		if by > 0 then
			table.insert(grew, { group = group, by = by })
		end
	end
	for group, count in before do
		if after[group] == nil then
			total -= count
		end
	end
	table.sort(grew, function(a, b)
		return if a.by == b.by then a.group < b.group else a.by > b.by
	end)
	return { total = total, grew = grew }
end

return Leaks
