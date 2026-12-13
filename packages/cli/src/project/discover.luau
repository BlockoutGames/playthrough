--!strict
-- Finds spec files: every *.e2e.luau (end-to-end) or *.spec.luau (unit) under a folder, sorted,
-- optionally kept to those whose path contains one of the filters given on the command line.

local fs = require("@lune/fs")
local paths = require("../util/paths")

local discover = {}

export type SpecFile = {
	file: string, -- relative to the project: "e2e/shop/Buy.e2e.luau"
	path: { string }, -- instance names below the mounted root: { "e2e", "shop", "Buy.e2e" }
}

export type Kind = "e2e" | "unit"

local SUFFIXES: { [Kind]: string } = { e2e = "%.e2e%.luau$", unit = "%.spec%.luau$" }

function discover.isSpec(fileName: string, kind: Kind?): boolean
	local resolved: Kind = kind or "e2e"
	return string.match(fileName, SUFFIXES[resolved]) ~= nil
end

function discover.specs(folder: string, filters: { string }?, kind: Kind?): { SpecFile }
	if not fs.isDir(folder) then
		error(`the specs folder {folder} does not exist (set it in playthrough.toml)`, 0)
	end
	local found: { SpecFile } = {}
	local function walk(directory: string)
		for _, name in fs.readDir(directory) do
			local full = paths.join(directory, name)
			if fs.isDir(full) then
				walk(full)
			elseif discover.isSpec(name, kind) then
				local segments = paths.segments(full)
				segments[#segments] = paths.instanceName(segments[#segments])
				table.insert(found, { file = paths.normalize(full), path = segments })
			end
		end
	end
	walk(paths.normalize(folder))
	table.sort(found, function(a, b)
		return a.file < b.file
	end)
	if filters and #filters > 0 then
		local kept = {}
		for _, spec in found do
			for _, filter in filters do
				if string.find(string.lower(spec.file), string.lower(paths.normalize(filter)), 1, true) then
					table.insert(kept, spec)
					break
				end
			end
		end
		return kept
	end
	return found
end

return discover
