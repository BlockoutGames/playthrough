--!strict
-- playthrough.toml: where the game's project, specs and runtime are. Every key is optional;
-- a project that keeps the defaults needs no file at all.
--
--   project = "default.project.json"   # the Rojo project the test place is built from
--   builder = "rojo"                   # what builds it: "rojo" or "argon"
--   specs = "e2e"                      # the folder searched for *.e2e.luau files
--   unit = "tests"                     # the folder searched for *.spec.luau files
--   runtime = "DevPackages/Playthrough" # where specs require Playthrough from
--   timeout = 300                      # seconds per spec file, Studio's start included
--   workers = 1                        # Studio instances run side by side
--   retries = 0                        # times a failed spec file runs again
--   coverage = ["src"]                 # what --coverage measures
--   coverageThreshold = 0              # --coverage fails the run below this percentage
--   coverageDir = "coverage"           # where the coverage report goes (default: coverage in the report)
--   report = ".playthrough"            # where the HTML report is written

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local config = {}

export type Config = {
	project: string,
	builder: string,
	specs: string,
	unit: string,
	runtime: string,
	timeout: number,
	workers: number,
	retries: number,
	studio: string?,
	coverage: { string },
	coverageThreshold: number,
	coverageDir: string?, -- nil: the coverage folder inside the report
	report: string,
}

config.FILE = "playthrough.toml"

local DEFAULTS: Config = {
	project = "default.project.json",
	builder = "rojo",
	specs = "e2e",
	unit = "tests",
	runtime = "DevPackages/Playthrough",
	timeout = 300,
	workers = 1,
	retries = 0,
	studio = nil,
	coverage = { "src" },
	coverageThreshold = 0,
	coverageDir = nil,
	report = ".playthrough",
}

local KINDS: { [string]: string } = {
	project = "string",
	builder = "string",
	specs = "string",
	unit = "string",
	runtime = "string",
	timeout = "number",
	workers = "number",
	retries = "number",
	studio = "string",
	coverage = "table",
	coverageThreshold = "number",
	coverageDir = "string",
	report = "string",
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
	if loaded.builder ~= "rojo" and loaded.builder ~= "argon" then
		error(`{file}: builder must be "rojo" or "argon"`, 0)
	end
	if loaded.timeout <= 0 then
		error(`{file}: timeout must be above 0`, 0)
	end
	for _, entry in loaded.coverage do
		if type(entry) ~= "string" then
			error(`{file}: coverage must be a list of paths, such as ["src"]`, 0)
		end
	end
	if loaded.coverageThreshold < 0 or loaded.coverageThreshold > 100 then
		error(`{file}: coverageThreshold must be from 0 to 100`, 0)
	end
	if loaded.retries < 0 or loaded.retries > 5 or loaded.retries % 1 ~= 0 then
		error(`{file}: retries must be a whole number from 0 to 5`, 0)
	end
	if loaded.workers < 1 or loaded.workers % 1 ~= 0 then
		error(`{file}: workers must be a whole number of at least 1`, 0)
	end
	return loaded
end

return config
