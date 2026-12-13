--!strict
-- The coverage the Studio plugin shows: the last run with coverage in the report folder (the
-- end-to-end run first), each file with its lines and the place in the game the sourcemap
-- gives it, so the plugin can open the script at a missed line.

local config = require("../config/config")
local document = require("../report/document")
local place = require("./place")
local site = require("../report/site")

local coverageMap = {}

coverageMap.MISSED = 200 -- missed lines sent per file

-- file -> the instance names from the DataModel down ({ "ServerScriptService", "Shop" }).
coverageMap.instances = place.instances

function coverageMap.build(settings: config.Config, map: any?): any
	local runs = site.shown(settings.report.folder)
	local doc = nil
	for _, kind in { "end-to-end", "integration", "unit" } do
		local candidate = runs[kind]
		if not doc and candidate and candidate.coverage then
			doc = candidate
		end
	end
	if not doc then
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
