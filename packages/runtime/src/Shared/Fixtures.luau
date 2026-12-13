--!strict
-- Fixtures (test.extend): values a test receives, set up for it and torn down after it. Each
-- fixture runs on its own thread up to `use(value)` and waits there until the test is over, so
-- the code after `use` is its teardown.
--
-- A fixture is set up the first time the test, a hook or another fixture reads its name from the
-- argument table, so a test pays only for what it reads. Luau cannot wait inside a table read
-- (__index), so when the fixture has to wait while it sets up (a session command), the read
-- stops whoever made it; that hook, test or fixture waits for the fixture outside the read and
-- starts over. Reading fixtures first, before anything else, keeps that free. Pure.

local Expect = require("./Expect")
local Spec = require("./Spec")

local Fixtures = {}

export type Scheduler = { spawn: (fn: () -> ()) -> thread, step: () -> () }

export type Set = {
	argument: any, -- what the test receives: the fixtures, and the context's members beside them
	-- Calls fn(argument), starting it over when it read a fixture that had to wait. A failure is
	-- raised as { playthroughCaught = { problem, trace } }, for the runner to report as it was.
	call: (fn: (argument: any) -> ()) -> (),
	teardown: () -> (), -- tears down what was set up, last first; raises the first failure
}

type Running = {
	name: string,
	ready: boolean,
	released: boolean,
	finished: boolean,
	value: any,
	problem: string?,
	waitingFor: string?, -- the fixture it stopped at, while it waits to start over
}

type Caught = { problem: any, trace: string }

local function describe(caught: Caught): string
	if Expect.isFailure(caught.problem) then
		return caught.problem.message
	end
	return `{tostring(caught.problem)}\n{caught.trace}`
end

-- The fixtures of one test. `context` (the session, or nil in a unit spec) shows through the
-- argument for every name that is not a fixture.
function Fixtures.new(definitions: Spec.Fixtures, context: any, scheduler: Scheduler): Set
	local running: { [string]: Running } = {}
	local owner: { [thread]: Running } = {} -- each fixture's thread
	local ready: { Running } = {} -- in the order they became ready: a fixture after those it read
	local argument: any = nil

	-- fn(argument) until it does not stop at a fixture that is setting up: nil, or its error.
	local function attempt(fn: (argument: any) -> ()): Caught?
		local me = owner[coroutine.running()]
		while true do
			local waiting: string? = nil
			local caught: Caught? = nil
			local ok = xpcall(fn, function(problem: any)
				waiting = if type(problem) == "table" then problem.playthroughFixtureWait else nil
				caught = if waiting then nil else { problem = problem, trace = debug.traceback(nil, 2) }
			end, argument)
			if ok or not waiting then
				return caught
			end
			local state = running[waiting :: string]
			if me then
				me.waitingFor = waiting
			end
			while not state.ready and not state.finished do
				scheduler.step()
			end
			if me then
				me.waitingFor = nil
			end
		end
	end

	local function start(name: string)
		local state: Running = { name = name, ready = false, released = false, finished = false }
		running[name] = state
		local function use(value: any)
			assert(not state.ready, `fixture "{name}" called use() twice`)
			state.value = value
			state.ready = true
			table.insert(ready, state)
			while not state.released do
				scheduler.step()
			end
		end
		scheduler.spawn(function()
			owner[coroutine.running()] = state
			local caught = attempt(function(given: any)
				definitions[name](use, given)
			end)
			state.problem = if caught then describe(caught) else nil
			state.finished = true
		end)
	end

	local function read(name: string): any
		if not running[name] then
			start(name)
		end
		local state = running[name]
		if state.ready then
			return state.value
		elseif state.finished then
			Expect.fail(`fixture "{name}" failed: {state.problem or "it returned without calling use(value)"}`)
		end
		local reader = owner[coroutine.running()]
		local node: Running? = state
		while node and reader do
			if node == reader then
				Expect.fail(
					if state == reader
						then `fixture "{name}" depends on itself`
						else `fixtures "{reader.name}" and "{name}" read each other`
				)
			end
			node = if node.waitingFor then running[node.waitingFor] else nil
		end
		if reader and reader.ready then
			Expect.fail(`fixture "{reader.name}" read "{name}" after use(value): read it before`)
		end
		-- It is setting up and has to wait: stop the reader, which waits outside this read.
		error({ playthroughFixtureWait = name }, 0)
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

	local function call(fn: (argument: any) -> ())
		local caught = attempt(fn)
		if caught then
			error({ playthroughCaught = caught }, 0)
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

	return { argument = argument, call = call, teardown = teardown }
end

return Fixtures
