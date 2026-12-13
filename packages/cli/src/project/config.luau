--!strict
-- playthrough.toml: where the game's project, specs and runtime are. Every key is optional;
-- a project that keeps the defaults needs no file at all.
--
--   project = "default.project.json"   # the Rojo project the test place is built from
--   specs = "e2e"                      # the folder searched for *.e2e.luau files
--   unit = "tests"                     # the folder searched for *.spec.luau files
--   runtime = "DevPackages/Playthrough" # where specs require Playthrough from
--   timeout = 300                      # seconds per spec file, Studio's start included
--   workers = 1                        # Studio instances run side by side

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local config = {}

export type Config = {
	project: string,
	specs: string,
	unit: string,
	runtime: string,
	timeout: number,
	workers: number,
	studio: string?,
}

config.FILE = "playthrough.toml"

local DEFAULTS: Config = {
	project = "default.project.json",
	specs = "e2e",
	unit = "tests",
	runtime = "DevPackages/Playthrough",
	timeout = 300,
	workers = 1,
	studio = nil,
}

local KINDS: { [string]: string } = {
	project = "string",
	specs = "string",
	unit = "string",
	runtime = "string",
	timeout = "number",
	workers = "number",
	studio = "string",
}

-- Reads and checks the file (or `path`); a missing file means the defaults.
function config.load(path: string?): Config
	local file = path or config.FILE
	local loaded = table.clone(DEFAULTS)
	if not fs.isFile(file) then
		if path then
			error(`{file} does not exist`, 0)
		end
		return loaded
	end
	local ok, decoded = pcall(function()
		return serde.decode("toml", fs.readFile(file))
	end)
	if not ok then
		error(`{file} is not valid TOML: {decoded}`, 0)
	end
	for key, value in decoded :: { [string]: any } do
		local kind = KINDS[key]
		if kind == nil then
			error(`{file}: unknown key {string.format("%q", key)}`, 0)
		elseif type(value) ~= kind then
			error(`{file}: {key} must be a {kind}`, 0)
		end
		(loaded :: any)[key] = value
	end
	if loaded.timeout <= 0 then
		error(`{file}: timeout must be above 0`, 0)
	end
	if loaded.workers < 1 or loaded.workers % 1 ~= 0 then
		error(`{file}: workers must be a whole number of at least 1`, 0)
	end
	return loaded
end

return config
