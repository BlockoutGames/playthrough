--!strict
-- Fixtures (test.extend): values a test receives, set up before it and torn down after it. Every
-- fixture the test's extend chain declares is set up before its beforeEach hooks, one after
-- another in the chain's order, each on its own thread up to `use(value)`; it waits there until
-- the test is over, so the code after `use` is its teardown.
--
-- A fixture reads the ones it needs from its context. One that is set up later in the order is
-- started right there; it must reach use(value) without waiting, since Luau cannot wait inside a
-- table read. One that waits (a session command) goes in an earlier extend instead. Pure.

local Expect = require("../Assertions/Expect")
local Spec = require("./Spec")

local Fixtures = {}

export type Scheduler = { spawn: (fn: () -> ()) -> thread, step: () -> () }

export type Set = {
	argument: any, -- what the test receives: the fixtures, and the context's members beside them
	setUp: () -> (), -- sets up every fixture, in order; raises the first that fails
	teardown: () -> (), -- tears down what was set up, last first; raises the first failure
}

type Running = {
	name: string,
	ready: boolean,
	released: boolean,
	finished: boolean,
	problem: string?,
	startedBy: Running?, -- the fixture whose read started it
}

local function describe(problem: any): string
	if Expect.isFailure(problem) then
		return problem.message
	end
	return `{tostring(problem)}\n{debug.traceback(nil, 3)}`
end

local function failure(state: Running): string
	return `fixture "{state.name}" failed: {state.problem or "it returned without calling use(value)"}`
end

-- The fixtures of one test. `context` (the session, or nil in a unit spec) shows through the
-- argument for every name that is not a fixture.
function Fixtures.new(list: Spec.FixtureList, context: any, scheduler: Scheduler): Set
	local definitions: { [string]: Spec.Fixture } = {}
	for _, entry in list do
		definitions[entry.name] = entry.fixture
	end
	local running: { [string]: Running } = {}
	local owner: { [thread]: Running } = {} -- each fixture's thread
	local ready: { Running } = {} -- in the order they became ready: a fixture after those it read
	local argument: any = nil

	local function start(name: string, startedBy: Running?): Running
		local state: Running = { name = name, ready = false, released = false, finished = false, startedBy = startedBy }
		running[name] = state
		local function use(value: any)
			assert(not state.ready, `fixture "{name}" called use() twice`)
			-- A plain field from now on: reading it is a table read, with nothing to wait for.
			rawset(argument, name, value)
			state.ready = true
			table.insert(ready, state)
			while not state.released do
				scheduler.step()
			end
		end
		scheduler.spawn(function()
			owner[coroutine.running()] = state
			xpcall(definitions[name], function(problem: any)
				state.problem = describe(problem)
			end, use, argument)
			state.finished = true
		end)
		return state
	end

	-- A fixture read before it is ready: by a fixture setting up, or by one that read nil.
	local function read(name: string): any
		local reader = owner[coroutine.running()]
		local state = running[name]
		if state and not state.ready and not state.finished then
			local node: Running? = reader
			while node do
				if node == state then
					Expect.fail(
						if reader == state
							then `fixture "{name}" depends on itself`
							else `fixtures "{(reader :: Running).name}" and "{name}" read each other`
					)
				end
				node = node.startedBy
			end
		end
		state = state or start(name, reader)
		if state.ready then
			return rawget(argument, name)
		elseif state.finished then
			Expect.fail(failure(state))
		end
		return Expect.fail(
			`fixture "{name}" was read before it was set up, and it waits while it sets up: declare it in an earlier test.extend than the fixtures that read it`
		)
	end

	argument = setmetatable({}, {
		__index = function(_, key: any): any
			if definitions[key] then
				return read(key)
			elseif context == nil then
				return nil
			end
			local value = context[key]
			if type(value) == "function" then
				-- A method called with a colon gets the context, not this table.
				return function(self: any, ...: any): ...any
					return value(if self == argument then context else self, ...)
				end
			end
			return value
		end,
	})

	local function setUp()
		for _, entry in list do
			local state = running[entry.name] or start(entry.name, nil)
			while not state.ready and not state.finished do
				scheduler.step()
			end
			if not state.ready then
				Expect.fail(failure(state))
			end
		end
	end

	local function teardown()
		local first: string? = nil
		for index = #ready, 1, -1 do
			local state = ready[index]
			state.released = true
			while not state.finished do
				scheduler.step()
			end
			if state.problem and not first then
				first = `fixture "{state.name}" failed in its teardown: {state.problem}`
			end
		end
		-- One still setting up when the test ended comes down as soon as it reaches use.
		for _, state in running do
			state.released = true
		end
		if first then
			Expect.fail(first)
		end
	end

	return { argument = argument, setUp = setUp, teardown = teardown }
end

return Fixtures
