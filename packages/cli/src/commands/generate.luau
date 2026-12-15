--!strict
-- playthrough generate <module>: writes tests for each member of a module that no spec tests, in
-- the module's spec at its default place. By default it runs the module and writes what each call
-- did (generate/explore); --static writes the TODO skeleton read from the source alone
-- (generate/spec.luau). A new spec file is created; an existing one only gains tests, and a test
-- whose name it has already is left out.
--
-- --json prints { version, module, file, level, alias, exists, specs, written, tests: [{ name,
-- member, kind, code, snippet }], text, problem, findings, dropped, survivors }: `text` is the
-- whole file as it would be written, `specs` the spec files that require the module, `findings`
-- the calls that crashed or never finished, `dropped` the ones left out and why, `survivors` the
-- code changes (mutants) no test catches. --member keeps one function's tests.

local fs = require("@lune/fs")
local args = require("../util/args")
local common = require("../levels/common")
local embedded = require("../embedded")
local explore = require("../generate/explore")
local inspect = require("../generate/inspect")
local instances = require("../unit/instances")
local inspectCommand = require("./inspect")
local json = require("../util/json")
local spec = require("../generate/spec")

return {
	name = "generate",
	usage = "generate <module>",
	summary = "Write tests for a module's untested functions into its spec",
	options = { "config", "json", "level", "dry-run", "member", "static" },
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
		local plan: explore.Plan
		if parsed.flags.static then
			plan = spec.plan(report, specFile, settings.runtime, existing, member) :: any
		else
			local tree, treeProblem = instances.fromProject(settings.project, settings.builder)
			plan = explore.plan(report, specFile, {
				runtime = settings.runtime,
				runtimeFiles = embedded.runtime,
				tree = tree,
				treeProblem = treeProblem,
				existing = existing,
				member = member,
			})
		end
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
				findings = plan.findings,
				dropped = plan.dropped,
				survivors = plan.survivors,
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
		local leftOut: { string } = plan.dropped or {}
		local findings: { string } = plan.findings or {}
		if #tests == 0 then
			print(
				if #report.members == 0
					then `{file} exports no functions to test`
					elseif #leftOut > 0 or #findings > 0 then `nothing to write for {file}`
					else `every function of {file} is tested already; {specFile} is left as it is`
			)
		elseif parsed.flags["dry-run"] then
			print(text)
		else
			local verb = if exists then "added to" else "wrote"
			print(`{verb} {specFile}: {#tests} tests for {table.concat(members, ", ")}`)
			if parsed.flags.static then
				print("Replace each TODO with the exact value, then run: playthrough test --unit " .. specFile)
			else
				print(
					"Each test expects what the module does today: review them, then run: playthrough test --unit "
						.. specFile
				)
			end
		end
		for _, finding in findings do
			print(`  finding: {finding}`)
		end
		for _, dropped in leftOut do
			print(`  left out: {dropped}`)
		end
		local survivors: { string } = plan.survivors or {}
		for _, survivor in survivors do
			print(`  no test catches: {survivor}`)
		end
		return 0
	end,
}
