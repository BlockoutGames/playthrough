--!strict
-- The coverage the Studio plugin shows: the last run with coverage in the report folder (the
-- end-to-end run first), each file with its lines and the place in the game the sourcemap
-- gives it, so the plugin can open the script at a missed line.

local config = require("../project/config")
local document = require("../report/document")
local paths = require("../util/paths")
local place = require("../project/place")
local site = require("../report/site")

local coverageMap = {}

coverageMap.MISSED = 200 -- missed lines sent per file

-- file -> the instance names from the DataModel down ({ "ServerScriptService", "Shop" }).
function coverageMap.instances(root: any): { [string]: { string } }
	local found: { [string]: { string } } = {}
	local function visit(node: any, trail: { string })
		for _, file in node.filePaths or {} do
			if string.match(file, "%.luau?$") then
				found[paths.normalize(file)] = table.clone(trail)
			end
		end
		for _, child in node.children or {} do
			local inner = table.clone(trail)
			table.insert(inner, child.name)
			visit(child, inner)
		end
	end
	visit(root, {})
	return found
end

function coverageMap.build(settings: config.Config, map: any?): any
	local runs = site.runs(settings.report.folder)
	local doc = runs["end-to-end"]
	if not doc or not doc.coverage then
		doc = runs.unit
	end
	if not doc or not doc.coverage then
		return { files = {} }
	end
	local result = document.summary(doc) :: any
	if map == nil then
		local ok, made = pcall(place.sourcemap, settings.project, settings.builder)
		map = if ok then made else nil
	end
	local where = if map then coverageMap.instances(map) else {}
	local files = {}
	for _, file in result.files do
		local missed = {}
		for index = 1, math.min(#file.missed, coverageMap.MISSED) do
			table.insert(missed, file.missed[index])
		end
		table.insert(files, {
			file = file.file,
			instance = where[file.file],
			percent = file.percent,
			covered = file.covered,
			total = file.total,
			missed = missed,
		})
	end
	table.sort(files, function(a, b)
		if a.percent ~= b.percent then
			return a.percent < b.percent
		end
		return a.file < b.file
	end)
	return { kind = doc.kind, at = doc.startedAt, percent = result.percent, files = files }
end

return coverageMap
