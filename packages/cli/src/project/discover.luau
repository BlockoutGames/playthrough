--!strict
-- Finds spec files: every *.e2e.luau (end-to-end) or unit spec (*.spec.luau, and Jest-Lua's
-- *.spec.lua, *.test.luau and *.test.lua) under a folder, sorted,
-- optionally kept to those whose path contains one of the filters given on the command line.

local fs = require("@lune/fs")
local glob = require("../util/glob")
local paths = require("../util/paths")

local discover = {}

export type SpecFile = {
	file: string, -- relative to the project: "e2e/shop/Buy.e2e.luau"
	path: { string }, -- instance names below the mounted root: { "e2e", "shop", "Buy.e2e" }
}

export type Kind = "e2e" | "unit"

local SUFFIXES: { [Kind]: { string } } = { e2e = { "%.e2e%.luau$" }, unit = { "%.spec%.luau?$", "%.test%.luau?$" } }

function discover.isSpec(fileName: string, kind: Kind?): boolean
	local resolved: Kind = kind or "e2e"
	for _, suffix in SUFFIXES[resolved] do
		if string.match(fileName, suffix) then
			return true
		end
	end
	return false
end

-- `ignore` leaves out files matching one of its globs ([run] ignore, [unit] ignore).
function discover.specs(folder: string, filters: { string }?, kind: Kind?, ignore: { string }?): { SpecFile }
	if not fs.isDir(folder) then
		error(`the specs folder {folder} does not exist (set specs under [run] or [unit] in playthrough.toml)`, 0)
	end
	local found: { SpecFile } = {}
	local function walk(directory: string)
		for _, name in fs.readDir(directory) do
			local full = paths.join(directory, name)
			if fs.isDir(full) then
				walk(full)
			elseif discover.isSpec(name, kind) and not (ignore and glob.any(ignore, paths.normalize(full))) then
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

-- The spec files of one shard, from `--shard i/n`: every nth file starting at the ith, so each
-- folder's files spread over the machines instead of landing on one.
function discover.shard(specs: { SpecFile }, text: string): { SpecFile }
	local index, total = string.match(text, "^(%d+)/(%d+)$")
	local i, n = tonumber(index), tonumber(total)
	if i == nil or n == nil or n < 1 or i < 1 or i > n then
		error(`--shard takes i/n with 1 <= i <= n, such as 2/4; got {text}`, 0)
	end
	local kept = {}
	for position, spec in specs do
		if (position - 1) % n == i - 1 then
			table.insert(kept, spec)
		end
	end
	return kept
end

return discover
