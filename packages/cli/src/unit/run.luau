--!strict
-- Runs unit spec files (*.spec.luau) in Lune with the same Spec and Runner the Studio harness
-- uses, so `spec`, `describe`, `test`, hooks, only/skip, grep and timeouts behave the same in a
-- unit spec as in an end-to-end one. The tests receive no session.
--
-- A file that returns nothing is a Jest-Lua spec: it registers its tests as it loads, with
-- Jest's globals (Shared/Jest.luau) in scope, so it is loaded inside a collection.

local task = require("@lune/task")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local Runner = require("../../../runtime/src/Shared/Runner")
local Spec = require("../../../runtime/src/Shared/Spec")
local discover = require("../project/discover")
local instances = require("./instances")
local loader = require("./loader")

local unit = {}

export type Options = {
	runtime: string,
	runtimeFiles: { [string]: string }?,
	grep: string?,
	replace: { [string]: string }?, -- instrumented sources, with --coverage
	globals: { [any]: any }?, -- the shared `_G`, where coverage counters land
	tree: instances.Tree?, -- the project's sourcemap, for specs that require by instance
	treeProblem: string?,
}

local scheduler: Runner.Scheduler = {
	spawn = function(fn)
		return task.spawn(fn)
	end,
	cancel = function(thread)
		task.cancel(thread)
	end,
	step = function()
		task.wait()
	end,
	clock = os.clock,
}

-- Runs each file in order through one loader, so modules load once for the whole run.
function unit.run(
	specs: { discover.SpecFile },
	options: Options,
	onFile: ((Protocol.FileResult) -> ())?
): { Protocol.FileResult }
	local modules: loader.Loader
	local function fromRuntime(path: string, fallback: any): any
		local found, value = pcall(modules.require, `{options.runtime}/{path}`)
		return if found then value else fallback
	end
	modules = loader.new({
		runtime = options.runtime,
		runtimeFiles = options.runtimeFiles,
		replace = options.replace,
		globals = options.globals,
		tree = options.tree,
		treeProblem = options.treeProblem,
		jest = function()
			return modules.require(`{options.runtime}/Shared/Jest.luau`)
		end,
	})
	-- The Runner of the runtime the specs load, not the CLI's own copy: they must share one
	-- Expect, whose soft failures the Runner collects. The CLI's copy is the fallback for a runtime
	-- path with no Shared/Runner (the specs then fail to load on their own).
	local runner = fromRuntime("Shared/Runner.luau", Runner)
	local spec = fromRuntime("Shared/Spec.luau", Spec)
	local jestGlobals = fromRuntime("Shared/Jest.luau", nil)
	local results = {}
	for _, file in specs do
		local started = os.clock()
		local result: Protocol.FileResult = { file = file.file, tests = {}, logs = {}, seconds = 0 }
		-- Loaded inside a collection, so a Jest-Lua file's tests are collected as it loads.
		local definition: any = nil
		local jestFile = spec.define(function()
			definition = modules.require(file.file, jestGlobals)
		end)
		local loaded, jestTests = pcall(jestFile.collect, jestFile)
		local collected, tests: any, timeout = loaded, jestTests, nil
		if not loaded then
			result.error = `the spec failed to load: {jestTests}`
		elseif type(definition) == "table" and definition.kind == "PlaythroughSpec" then
			collected, tests = pcall(definition.collect, definition)
			timeout = definition.options.timeout
			if not collected then
				result.error = `the spec body failed: {tests}`
			end
		elseif definition ~= nil then
			collected = false
			result.error = "the spec module does not return Playthrough.spec(...)"
		end
		if collected then
			result.tests = runner.run(tests, {
				scheduler = scheduler,
				context = nil,
				timeout = timeout,
				grep = options.grep,
				chunkName = file.file,
			})
		end
		result.seconds = os.clock() - started
		table.insert(results, result)
		if onFile then
			onFile(result)
		end
	end
	return results
end

return unit
