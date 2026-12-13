--!strict
-- playthrough generate <module>: writes tests for each member of a module that no spec tests, in
-- the module's spec at its default place (generate/spec.luau). A new spec file is created; an
-- existing one only gains tests, and a test whose name it has already is left out.
--
-- --json prints { version, module, file, level, alias, exists, specs, written, tests: [{ name,
-- member, kind, code, snippet }], text, problem }: `text` is the whole file as it would be
-- written, `specs` the spec files that require the module. --member keeps one function's tests.

local fs = require("@lune/fs")
local args = require("../util/args")
local common = require("../levels/common")
local inspect = require("../generate/inspect")
local inspectCommand = require("./inspect")
local json = require("../util/json")
local spec = require("../generate/spec")

return {
	name = "generate",
	usage = "generate <module>",
	summary = "Write tests for a module's untested functions into its spec",
	options = { "config", "json", "level", "dry-run", "member" },
	run = function(parsed: args.Parsed): number
		local file, specs, settings = inspectCommand.target(parsed)
		local level = args.text(parsed, "level") or "unit"
		if level ~= "unit" and level ~= "integration" then
			error("--level takes unit or integration", 0)
		end
		local specFile = spec.location(file, level :: any, common.roots(settings))
		local exists = fs.isFile(specFile)
		if exists and not table.find(specs, specFile) then
			table.insert(specs, specFile)
		end
		local report = inspect.module(file, specs)
		local member = args.text(parsed, "member")
		if member then
			local known = false
			for _, each in report.members do
				known = known or each.name == member
			end
			if not known then
				error(`{file} exports no function named {member}`, 0)
			end
		end
		local existing = if exists then fs.readFile(specFile) else nil
		local plan = spec.plan(report, specFile, settings.runtime, existing, member)
		local tests, text, problem = plan.tests, plan.text, plan.problem
		local written = false
		if text and not parsed.flags["dry-run"] then
			local folder = string.match(specFile, "^(.*)/[^/]+$")
			if folder and not fs.isDir(folder) then
				fs.writeDir(folder)
			end
			fs.writeFile(specFile, text)
			written = true
		end
		if parsed.flags.json then
			print(json.encode({
				version = 1,
				module = file,
				file = specFile,
				level = level,
				alias = plan.alias,
				exists = exists,
				specs = report.specs,
				written = written,
				tests = tests,
				text = text,
				problem = problem,
			}))
			return if problem then 1 else 0
		end
		if problem then
			error(problem, 0)
		end
		local members = {}
		for _, generated in tests do
			if not table.find(members, generated.member) then
				table.insert(members, generated.member)
			end
		end
		if #tests == 0 then
			print(
				if #report.members == 0
					then `{file} exports no functions to test`
					else `every function of {file} is tested already; {specFile} is left as it is`
			)
		elseif parsed.flags["dry-run"] then
			print(text)
		else
			local verb = if exists then "added to" else "wrote"
			print(`{verb} {specFile}: {#tests} tests for {table.concat(members, ", ")}`)
			print("Replace each TODO with the exact value, then run: playthrough test --unit " .. specFile)
		end
		return 0
	end,
}
