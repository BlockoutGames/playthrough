--!strict
-- Runs spec files in the open place, as the command line's boot script does in a place it built:
-- puts the harness in, reads the spec's options, starts a multiplayer test (a Run session for
-- `clients = 0`) with the spec's network conditions, takes the harness out, and returns the
-- file's result: the table the server harness ended the test with.

local StudioTestService = game:GetService("StudioTestService")
local Connection = require("./Connection")
local Harness = require("./Harness")

local Run = {}

export type Options = { grep: string?, trace: boolean? }

local function failed(spec: Connection.Spec, message: string): any
	return { file = spec.file, tests = {}, logs = {}, seconds = 0, error = message }
end

local function start(clients: number, args: any): (boolean, any)
	return pcall(function()
		if clients == 0 then
			return StudioTestService:ExecuteRunModeAsync(args)
		end
		return StudioTestService:ExecuteMultiplayerTestAsync(clients, args)
	end)
end

local function runInserted(root: Instance, spec: Connection.Spec, options: Options): any
	local node: Instance? = root
	for _, name in spec.path do
		node = if node then node:FindFirstChild(name) else nil
	end
	if not node or not node:IsA("ModuleScript") then
		return failed(spec, "the spec module is missing from the harness")
	end
	local loaded, definition = pcall(require, node)
	if not loaded or type(definition) ~= "table" or definition.kind ~= "PlaythroughSpec" then
		return failed(
			spec,
			if loaded
				then "the spec module does not return Playthrough.spec(...)"
				else `the spec failed to load: {definition}`
		)
	end
	local clients = definition.options.clients or 1
	-- Studio keeps these settings across restarts: note the values before, put them back after.
	local network = (settings() :: any).Network
	local before: { [string]: any } = {}
	for key, value in definition.network or {} do
		before[key] = network[key]
		network[key] = value
	end
	local args = {
		playthrough = true,
		spec = spec.path,
		file = spec.file,
		grep = options.grep,
		trace = options.trace,
		dataStores = definition.options.dataStores,
	}
	-- A Run session asked for before Studio's place is idle starts without its arguments and
	-- never ends. shortcut: a fixed wait, as the boot script does; replace it if Studio exposes idleness.
	if clients == 0 then
		task.wait(3)
	end
	local began = os.clock()
	local ok, result = start(clients, args)
	-- Studio can end a test at once, before the place is idle; one retry after it settles.
	if ok and result == nil and os.clock() - began < 3 then
		task.wait(3)
		ok, result = start(clients, args)
	end
	for key, value in before do
		network[key] = value
	end
	if not ok then
		return failed(spec, `Studio could not start the test: {result}`)
	elseif result == nil then
		return failed(spec, "the test session ended without a result (it was stopped, or the server crashed)")
	end
	return result
end

-- Runs one spec file with `harness` in the place, and takes it out again whatever happens.
function Run.spec(harness: Connection.Harness, spec: Connection.Spec, options: Options): any
	local inserted, problem = pcall(Harness.insert, harness)
	if not inserted then
		return failed(spec, tostring(problem))
	end
	local ok, result = pcall(runInserted, (problem :: Harness.Inserted).root, spec, options)
	Harness.remove(problem :: Harness.Inserted)
	return if ok then result else failed(spec, tostring(result))
end

-- Runs `specs` one after another, building the harness once from the files as they are now, and
-- sends each result to `playthrough serve`. `onResult` sees each as it finishes.
function Run.all(
	connection: Connection.Connection,
	specs: { Connection.Spec },
	options: Options,
	onResult: ((spec: Connection.Spec, result: any) -> ())?
): { any }
	local harness = connection.harness()
	local results = {}
	for _, spec in specs do
		local result = Run.spec(harness, spec, options)
		table.insert(results, result)
		pcall(connection.report, result)
		if onResult then
			onResult(spec, result)
		end
	end
	return results
end

return Run
