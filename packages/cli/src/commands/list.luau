--!strict
-- playthrough list: every spec file and its tests, with each test's line, as JSON on stdout,
-- without running anything. Editors build their test trees from it.
--
-- { "version": 1, "files": [{ "file", "kind": "e2e" | "unit", "tests": [{ "name", "line", "skip" }], "error" }] }

local fs = require("@lune/fs")
local json = require("../util/json")
local args = require("../util/args")
local config = require("../project/config")
local discover = require("../project/discover")
local embedded = require("../embedded")
local instances = require("../unit/instances")
local unit = require("../unit/run")

return {
	name = "list",
	usage = "list [filters...]",
	summary = "List the spec files and their tests as JSON, without running them",
	options = { "config" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local tree, treeProblem = instances.fromProject(settings.project, settings.builder, true)
		local files = {}
		local kinds: { discover.Kind } = { "e2e", "unit" }
		for _, kind in kinds do
			local folder = if kind == "e2e" then settings.run.specs else settings.unit.specs
			local specs = if fs.isDir(folder)
				then discover.specs(folder, parsed.positional, kind :: discover.Kind)
				else {}
			for _, listed in
				unit.list(specs, {
					runtime = settings.runtime,
					runtimeFiles = embedded.runtime,
					tree = tree,
					treeProblem = treeProblem,
				})
			do
				table.insert(files, {
					file = listed.file,
					kind = kind,
					tests = listed.tests,
					error = listed.error, -- left out when the file loaded
				})
			end
		end
		print(json.encode({ version = 1, files = files }))
		return 0
	end,
}
