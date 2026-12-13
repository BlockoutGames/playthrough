--!strict
-- Script locations in failure text ("ServerScriptService.Shop:31: attempt to index nil"), and
-- where each script is in the edit place: a client's copy under Players comes from
-- StarterPlayerScripts, StarterGui or StarterCharacterScripts. Pure, so it is tested in Lune.

local Locations = {}

export type Location = { text: string, path: { string }, line: number }

-- The services a game's scripts live in; any other first name is not a script path.
local ROOTS: { [string]: boolean } = {
	Workspace = true,
	Players = true,
	ReplicatedFirst = true,
	ReplicatedStorage = true,
	ServerScriptService = true,
	ServerStorage = true,
	StarterGui = true,
	StarterPack = true,
	StarterPlayer = true,
}

-- Each distinct location in `text`, in order.
function Locations.find(text: string): { Location }
	local found: { Location } = {}
	local seen: { [string]: boolean } = {}
	for path, line in string.gmatch(text, "([%a][%w_]*%.[%w_%.]*[%w_]):(%d+)") do
		local names = string.split(path, ".")
		local key = `{path}:{line}`
		if ROOTS[names[1]] and #names >= 2 and not seen[key] then
			seen[key] = true
			table.insert(found, { text = key, path = names, line = tonumber(line) :: number })
		end
	end
	return found
end

-- The paths to try in the edit place for a location's path, best first.
function Locations.candidates(path: { string }): { { string } }
	local list = { path }
	if path[1] == "Players" and #path >= 4 then
		local rest = table.move(path, 4, #path, 1, {})
		if path[3] == "PlayerScripts" then
			table.insert(list, { "StarterPlayer", "StarterPlayerScripts", table.unpack(rest) })
		elseif path[3] == "PlayerGui" then
			table.insert(list, { "StarterGui", table.unpack(rest) })
		end
	elseif path[1] == "Workspace" and #path >= 3 then
		-- A character's script: Workspace.<player>.<script> comes from StarterCharacterScripts.
		table.insert(list, { "StarterPlayer", "StarterCharacterScripts", table.unpack(path, 3) })
	end
	return list
end

return Locations
