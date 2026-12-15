--!strict
-- playthrough generate's default: tests from running the module. Each untested member is called
-- with arguments built from its types (generate/values.luau: an example, then each edge case), in
-- a sandbox (sandbox.luau); each call becomes a test that expects exactly what it did
-- (render.luau). Calls that crashed with a Luau error (attempt to index nil, ...) or never
-- finished are not written: they are findings. The spec is then run as written, twice; a test
-- that fails either time is dropped as unstable, until a run passes whole.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local inspect = require("./inspect")
local instances = require("../unit/instances")
local instrument = require("../coverage/instrument")
local literal = require("@self/literal")
local render = require("@self/render")
local sandbox = require("@self/sandbox")
local spec = require("./spec")
local values = require("./values")

local explore = {}

local HEADER = "Characterises %s as it behaves today (playthrough generate). Review each expectation: "
	.. "one that looks wrong is a bug in the module; fix the module, then generate again."
local RUNS = 2 -- times the written spec must pass whole

export type Options = {
	runtime: string,
	runtimeFiles: { [string]: string }?,
	tree: instances.Tree?,
	treeProblem: string?,
	existing: string?, -- the spec file's text, when there is one
	member: string?, -- only this member's tests
}

export type Plan = spec.Plan & {
	findings: { string }, -- calls that crashed or hung: maybe bugs in the module
	dropped: { string }, -- calls not written, and why
}

-- The calls to try for one member: its example arguments, then each edge case of each parameter.
local function seeds(member: inspect.Member, alias: string, report: inspect.Report): { sandbox.Candidate }
	local aliases = spec.typeAliases(report)
	local function build(params: { inspect.Param }): ({ string }, { string })
		local args, extra = spec.arguments(params, aliases)
		local setup = {}
		for _, line in extra do
			if string.sub(line, 1, 2) ~= "--" then
				table.insert(setup, line) -- a callback that returns a value, written above the call
			end
		end
		for index, arg in args do
			if arg == "{} :: any" then
				args[index] = "{}"
			end
		end
		return args, setup
	end
	local setup, target, subject = {}, `{alias}.{member.name}`, nil
	if member.kind == "method" then
		target = `{alias}:{member.name}`
		for _, other in report.members do
			if other.kind == "constructor" then
				local args, lines = build(other.params)
				subject = spec.instanceName(alias)
				table.move(lines, 1, #lines, 1, setup)
				table.insert(setup, `local {subject} = {alias}.new({table.concat(args, ", ")})`)
				target = `{subject}:{member.name}`
				break
			end
		end
	end
	local args, lines = build(member.params)
	table.move(lines, 1, #lines, #setup + 1, setup)
	local names = {}
	for _, param in member.params do
		table.insert(names, param.name)
	end
	local function candidate(list: { string }, label: string?): sandbox.Candidate
		local trimmed = table.clone(list)
		while trimmed[#trimmed] == "nil" do
			table.remove(trimmed)
		end
		-- A callback written above the call goes when its argument was left out.
		local used = {}
		local passed = " " .. table.concat(trimmed, " ") .. " "
		for _, line in setup do
			if not string.match(line, "^local function ") then
				passed ..= line .. " "
			end
		end
		for _, line in setup do
			local name = string.match(line, "^local function ([%w_]+)%(")
			if not name or string.find(passed, `%W{name}%W`) then
				table.insert(used, line)
			end
		end
		return {
			member = member.name,
			setup = used,
			target = target,
			args = trimmed,
			subject = subject,
			label = label,
			names = names,
		}
	end
	local out = { candidate(args, nil) }
	for index, param in member.params do
		if param.name ~= "..." and param.type then
			for _, edge in values.edges(param.type, aliases) do
				local edged = table.clone(args)
				edged[index] = edge.code
				table.insert(out, candidate(edged, `{edge.label} for {param.name}`))
			end
		end
	end
	return out
end

-- This machine's folders, as values may hold them: a test that expects one passes only here.
local function machineFolders(): { string }
	local found = {}
	for _, folder in { process.cwd, process.env.USERPROFILE, process.env.HOME } do
		local trimmed = string.gsub(folder or "", "[/\\]+$", "")
		if #trimmed > 3 then
			table.insert(found, trimmed)
			table.insert(found, (string.gsub(trimmed, "\\", "/")))
		end
	end
	return found
end

-- Whether `value` holds a string with one of `folders` in it.
local function onlyHere(value: any, folders: { string }, seen: { [any]: boolean }?): boolean
	if type(value) == "string" then
		for _, folder in folders do
			if string.find(value, folder, 1, true) then
				return true
			end
		end
	elseif type(value) == "table" then
		local visited = seen or {}
		if visited[value] then
			return false
		end
		visited[value] = true
		for key, item in value do
			if onlyHere(key, folders, visited) or onlyHere(item, folders, visited) then
				return true
			end
		end
	end
	return false
end

-- `text` as comment lines of at most 100 columns.
local function comment(text: string): string
	local lines, line = {}, "--"
	for word in string.gmatch(text, "%S+") do
		if #line + 1 + #word > 100 and line ~= "--" then
			table.insert(lines, line)
			line = "--"
		end
		line ..= " " .. word
	end
	table.insert(lines, line)
	return table.concat(lines, "\n")
end

-- The local a spec mocks a library as: "fs" for "@lune/fs", unless the module's alias has it.
local function fenceName(library: string, alias: string): string
	local name = string.match(library, "[%w_]+$") :: string
	return if name == alias then name .. "Mock" else name
end

-- Plans tests for `report`'s untested members by running them. The same as spec.plan's answer,
-- with what was found and left out.
function explore.plan(report: inspect.Report, specFile: string, options: Options): Plan
	local existing = options.existing
	local alias = (if existing then spec.existingAlias(existing, report.name) else nil) or spec.alias(report)
	local plan: Plan = { alias = alias, tests = {}, findings = {}, dropped = {} }
	-- One the instrumenter cannot count comes back as it is: it still runs.
	local instrumented = instrument.safe(fs.readFile(report.module), report.module, luau.compile)
	local context: sandbox.Context = {
		file = report.module,
		alias = alias,
		specFile = specFile,
		runtime = options.runtime,
		runtimeFiles = options.runtimeFiles,
		tree = options.tree,
		treeProblem = options.treeProblem,
		instrumented = instrumented,
	}

	local candidates = {}
	for _, member in report.members do
		if #member.tests == 0 and (options.member == nil or options.member == member.name) then
			for _, each in seeds(member, alias, report) do
				table.insert(candidates, each)
			end
		end
	end
	if #candidates == 0 then
		return plan
	end
	local run = sandbox.run(context, candidates)

	local fences: { [string]: string } = {}
	for _, library in sandbox.FENCES do
		fences[library] = fenceName(library, alias)
	end
	local folders = machineFolders()
	local tests: { render.Test } = {}
	local used: { [string]: { [string]: boolean } } = {} -- test name -> libraries it calls
	local bodies: { [string]: boolean } = {}
	local firsts: { [string]: boolean } = {}
	for index, candidate in candidates do
		local observation = run.observations[index]
		local call = `{candidate.target}({table.concat(candidate.args, ", ")})`
		if observation.setup then
			table.insert(plan.dropped, `{call}: its setup failed: {observation.setup}`)
			continue
		elseif observation.hung then
			table.insert(plan.findings, `{call} never finished: {observation.error}`)
			continue
		elseif observation.crash then
			table.insert(plan.findings, `{call} crashed: {observation.error}`)
			continue
		elseif
			onlyHere({ observation.values :: any, observation.error, observation.changed, observation.io }, folders)
		then
			table.insert(plan.dropped, `{call}: what it gives holds this machine's folders`)
			continue
		elseif existing and #observation.io > 0 then
			table.insert(plan.dropped, `{call} calls Lune's libraries, which {specFile} does not mock`)
			continue
		end
		local kind: "main" | "edge" = if firsts[candidate.member] then "edge" else "main"
		local made = render.test(candidate, observation, kind, fences)
		local body = string.match(made.code, "\n.*$") :: string
		if bodies[body] then
			continue -- another seed already made this same test
		end
		bodies[body] = true
		firsts[candidate.member] = true
		if existing and string.find(existing, literal.string(made.name), 1, true) then
			continue
		end
		used[made.name] = {}
		for _, io in observation.io do
			used[made.name][io.library] = true
		end
		table.insert(tests, made)
	end

	-- The spec as it will be written, with the libraries its tests call mocked (`all`: every one,
	-- so a run of it never reaches the machine). It is run until it passes whole RUNS times in a row.
	local function text(list: { render.Test }, all: boolean?): (string?, string?)
		local libraries = {}
		for _, made in list do
			for library in used[made.name] do
				libraries[library] = true
			end
		end
		local before = {}
		for _, library in sandbox.FENCES do
			if all or libraries[library] then
				table.insert(before, `local {fences[library]} = Playthrough.mock("{library}")`)
			end
		end
		if existing then
			return spec.merge(existing, report, specFile, list :: any)
		end
		return spec.render(
			report,
			specFile,
			options.runtime,
			alias,
			list :: any,
			comment(string.format(HEADER, report.module)),
			before
		)
	end
	local passes = 0
	while #tests > 0 and passes < RUNS do
		local written = text(tests, true) :: string
		local globals = sandbox.globals()
		local result = sandbox.runSpec(context, written, globals)
		local failed: { [string]: string } = {}
		for _, case in result.tests do
			if case.status ~= "passed" then
				failed[case.name] = case.error or case.status
			end
		end
		if result.error then
			plan.problem = `the generated spec did not load: {result.error}`
			break
		end
		if next(failed) == nil then
			passes += 1
		else
			passes = 0
			local kept = {}
			for _, made in tests do
				if failed[made.name] then
					table.insert(plan.dropped, `{made.name}: it failed when the spec ran: {failed[made.name]}`)
				else
					table.insert(kept, made)
				end
			end
			tests = kept
		end
	end
	plan.tests = tests :: any
	if #tests > 0 and not plan.problem then
		local written, why = text(tests)
		plan.text, plan.problem = written, why
	end
	return plan
end

return explore
