--!strict
-- Runs unit spec files (*.spec.luau) in Lune with the same Spec and Runner the Studio harness
-- uses, so `spec`, `describe`, `test`, hooks, only/skip, grep and timeouts behave the same in a
-- unit spec as in an end-to-end one. The tests receive no session.

local task = require("@lune/task")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local Runner = require("../../../runtime/src/Shared/Runner")
local discover = require("../project/discover")
local loader = require("./loader")

local unit = {}

export type Options = {
	runtime: string,
	runtimeFiles: { [string]: string }?,
	grep: string?,
	replace: { [string]: string }?, -- instrumented sources, with --coverage
	globals: { [any]: any }?, -- the shared `_G`, where coverage counters land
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
	local modules = loader.new({
		runtime = options.runtime,
		runtimeFiles = options.runtimeFiles,
		replace = options.replace,
		globals = options.globals,
	})
	-- The Runner of the runtime the specs load, not the CLI's own copy: they must share one
	-- Expect, whose soft failures the Runner collects. The CLI's copy is the fallback for a runtime
	-- path with no Shared/Runner (the specs then fail to load on their own).
	local found, loadedRunner = pcall(modules.require, `{options.runtime}/Shared/Runner.luau`)
	local runner = if found then loadedRunner else Runner
	local results = {}
	for _, spec in specs do
		local started = os.clock()
		local result: Protocol.FileResult = { file = spec.file, tests = {}, logs = {}, seconds = 0 }
		local loaded, definition = pcall(modules.require, spec.file)
		if not loaded then
			result.error = `the spec failed to load: {definition}`
		elseif type(definition) ~= "table" or definition.kind ~= "PlaythroughSpec" then
			result.error = "the spec module does not return Playthrough.spec(...)"
		else
			local collected, problem = pcall(definition.collect, definition)
			if collected then
				result.tests = runner.run(problem, {
					scheduler = scheduler,
					context = nil,
					timeout = definition.options.timeout,
					grep = options.grep,
					chunkName = spec.file,
				})
			else
				result.error = `the spec body failed: {problem}`
			end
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
