--!strict
-- playthrough inspect <module>: what a ModuleScript exports (functions, methods, constructors,
-- their parameters and types, its exported types) and which spec tests touch each member.
-- --json prints generate/inspect.luau's Report, for agents and editors.

local fs = require("@lune/fs")
local args = require("../util/args")
local common = require("../levels/common")
local config = require("../config/config")
local discover = require("../specs/discover")
local inspect = require("../generate/inspect")
local json = require("../util/json")
local paths = require("../util/paths")

-- The module argument, and every spec file in the project, from the settings.
local function target(parsed: args.Parsed): (string, { string }, config.Config)
	local file = parsed.positional[1]
	if not file or #parsed.positional > 1 then
		error(`{parsed.command} takes one module file: playthrough {parsed.command} src/shared/Prices.luau`, 0)
	end
	if not fs.isFile(file) then
		error(`there is no module at {file}`, 0)
	end
	local settings = config.load(args.text(parsed, "config"))
	return paths.normalize(file), discover.files(common.roots(settings)), settings
end

local function signature(member: inspect.Member): string
	local params = {}
	for _, param in member.params do
		table.insert(params, if param.type then `{param.name}: {param.type}` else param.name)
	end
	local separator = if member.kind == "method" then ":" else "."
	local returns = if member.returns then `: {member.returns}` else ""
	return `{separator}{member.name}({table.concat(params, ", ")}){returns}`
end

return {
	name = "inspect",
	usage = "inspect <module>",
	summary = "Show a module's functions, their types, and which are tested",
	options = { "config", "json" },
	target = target,
	run = function(parsed: args.Parsed): number
		local file, specs = target(parsed)
		local report = inspect.module(file, specs)
		if parsed.flags.json then
			print(json.encode(report))
			return 0
		end
		print(`{report.module} ({report.name})`)
		for _, member in report.members do
			local count = #member.tests
			local tested = if count == 0 then "untested" elseif count == 1 then "1 test" else `{count} tests`
			print(`  {report.name}{signature(member)}  line {member.line}, {tested}`)
		end
		if #report.members == 0 then
			print("  no exported functions found")
		end
		local types = {}
		for _, info in report.types do
			if info.exported then
				table.insert(types, info.name)
			end
		end
		if #types > 0 then
			print(`types: {table.concat(types, ", ")}`)
		end
		print(if #report.specs > 0 then `specs: {table.concat(report.specs, ", ")}` else "specs: none require it")
		return 0
	end,
}
