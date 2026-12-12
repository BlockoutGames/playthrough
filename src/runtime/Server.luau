--!strict
-- Server harness: runs one spec file in a Studio multiplayer test. It waits for the spec's
-- clients, runs each test with a timeout (hooks around it), records the result with the spec
-- line that failed and the failing client's screen, collects the game's errors and warnings,
-- and hands everything back to the launcher through StudioTestService:EndTest.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StudioTestService = game:GetService("StudioTestService")
local Expect = require("./Expect")
local Locator = require("./Locator")
local Spec = require("./Spec")

local Server = {}

local DEFAULT_TEST_TIMEOUT = 30
local DEFAULT_ACTION_TIMEOUT = 5
local JOIN_TIMEOUT = 90
local MAX_LOGS = 500

export type LogEntry = { source: string, level: string, message: string, at: number }

export type TestResult = {
	name: string,
	status: "passed" | "failed" | "skipped",
	seconds: number,
	error: string?,
	line: number?,
	snapshot: string?,
	steps: { { name: string, seconds: number } },
	logs: { LogEntry },
}

export type FileResult = {
	file: string,
	tests: { TestResult },
	error: string?,
	logs: { LogEntry },
	seconds: number,
}

-- A connected player, as tests see it. Every method that touches the screen is a command to
-- that player's client harness.
local ClientHandle = {}
ClientHandle.__index = ClientHandle

export type ClientHandle = typeof(setmetatable(
	{} :: {
		player: Player,
		index: number,
		_session: any,
	},
	ClientHandle
))

function ClientHandle._actionTimeout(self: ClientHandle): number
	return self._session._actionTimeout
end

function ClientHandle._send(self: ClientHandle, name: string, args: { [string]: any }, timeout: number?): any
	return self._session:_send(self, name, args, timeout)
end

-- The whole screen, to start a locator from.
function ClientHandle.screen(self: ClientHandle): Locator.Locator
	-- A ClientHandle is a Locator.Owner; the checker cannot match a metatable type to it.
	return Locator.new(self :: any, {})
end

function ClientHandle.locator(self: ClientHandle, selector: string): Locator.Locator
	return self:screen():locator(selector)
end

function ClientHandle.getByText(self: ClientHandle, text: string, options: Locator.TextOptions?): Locator.Locator
	return self:screen():getByText(text, options)
end

function ClientHandle.getByTestId(self: ClientHandle, id: string): Locator.Locator
	return self:screen():getByTestId(id)
end

function ClientHandle.getByRole(
	self: ClientHandle,
	role: string,
	options: (Locator.TextOptions & { name: string? })?
): Locator.Locator
	return self:screen():getByRole(role, options)
end

function ClientHandle.getByName(self: ClientHandle, name: string): Locator.Locator
	return self:screen():getByName(name)
end

-- Keyboard and mouse at the level of the whole screen.
function ClientHandle.press(self: ClientHandle, key: string)
	self:_send("press", { key = key })
end

function ClientHandle.keyDown(self: ClientHandle, key: string)
	self:_send("keyDown", { key = key })
end

function ClientHandle.keyUp(self: ClientHandle, key: string)
	self:_send("keyUp", { key = key })
end

-- Holds a key, for walking (`hold("W", 1)`) or a charged action.
function ClientHandle.hold(self: ClientHandle, key: string, seconds: number)
	self:_send("hold", { key = key, seconds = seconds }, seconds + self:_actionTimeout())
end

-- Types into whatever has focus.
function ClientHandle.type(self: ClientHandle, text: string)
	self:_send("type", { text = text })
end

-- Points are in GUI space, as AbsolutePosition reports them.
function ClientHandle.mouseMove(self: ClientHandle, point: Vector2)
	self:_send("mouseMove", { point = point })
end

function ClientHandle.mouseClick(self: ClientHandle, point: Vector2, options: { button: string?, count: number? }?)
	self:_send("mouseClick", { point = point, button = options and options.button, count = options and options.count })
end

function ClientHandle.wheel(self: ClientHandle, point: Vector2, delta: number)
	self:_send("wheel", { point = point, delta = delta })
end

-- What the player sees, as an outline of the interface (see Snapshot.luau).
function ClientHandle.snapshot(self: ClientHandle): string
	return self:_send("snapshot", {})
end

-- Runs a client function (Playthrough.clientFunction) on this client; returns its results.
function ClientHandle.call(self: ClientHandle, fn: Spec.ClientFunction, ...: any): ...any
	assert(type(fn) == "table" and fn.kind == "PlaythroughClientFunction", "call expects a Playthrough.clientFunction")
	local results = self:_send("call", { spec = self._session._specPath, name = fn.name, params = table.pack(...) })
	return table.unpack(results, 1, results.n)
end

-- Disconnects this player from the test and waits until the server sees them leave.
function ClientHandle.leave(self: ClientHandle)
	self:_send("leave", {})
	local deadline = os.clock() + JOIN_TIMEOUT
	while self.player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	assert(self.player.Parent ~= Players, `{self.player.Name} did not leave the test`)
end

local function failure(message: string, snapshot: string?): never
	error({ playthroughFailure = true, message = message, snapshot = snapshot }, 0)
end

-- The session a test receives: its clients, and waiting on the server's own state.
local Session = {}
Session.__index = Session

export type Session = typeof(setmetatable(
	{} :: {
		clients: { ClientHandle },
		_channel: RemoteEvent,
		_pending: { [number]: { done: boolean, reply: any } },
		_nextId: number,
		_actionTimeout: number,
		_specPath: { string },
		_steps: { { name: string, seconds: number } },
		_left: { [Player]: boolean },
	},
	Session
))

-- The nth player to join (1-based).
function Session.client(self: Session, index: number): ClientHandle
	local handle = self.clients[index]
	if not handle then
		error(`there is no client {index}: the session has {#self.clients}; raise the spec's clients option`, 2)
	end
	return handle
end

local function waitForClients(self: Session, count: number, timeout: number)
	local deadline = os.clock() + timeout
	while #self.clients < count and os.clock() < deadline do
		task.wait(0.1)
	end
	if #self.clients < count then
		error(`only {#self.clients} of {count} clients joined within {timeout}s`, 0)
	end
end

-- Adds players to the running session and returns their handles once their harness is ready.
function Session.addClients(self: Session, count: number): { ClientHandle }
	assert(count >= 1 and count % 1 == 0, "addClients(count) takes a whole number of at least 1")
	local before = #self.clients
	StudioTestService:AddPlayers(count)
	waitForClients(self, before + count, JOIN_TIMEOUT)
	return { table.unpack(self.clients, before + 1, before + count) }
end

-- Polls `check` on the server until it returns a truthy value, and returns that value.
function Session.waitFor<T>(self: Session, check: () -> T?, options: { timeout: number?, message: string? }?): T
	local timeout = (options and options.timeout) or self._actionTimeout
	local deadline = os.clock() + timeout
	repeat
		local value = check()
		if value then
			return value
		end
		task.wait()
	until os.clock() >= deadline
	return failure(`{(options and options.message) or "waitFor"}: still false after {timeout}s`)
end

-- A named part of a test; the report lists each step and its time.
function Session.step(self: Session, name: string, body: () -> ())
	local started = os.clock()
	body()
	table.insert(self._steps, { name = name, seconds = os.clock() - started })
end

function Session._send(
	self: Session,
	client: ClientHandle,
	name: string,
	args: { [string]: any },
	timeout: number?
): any
	if self._left[client.player] or client.player.Parent ~= Players then
		failure(`client {client.index} ({client.player.Name}) has left the test`)
	end
	local id = self._nextId
	self._nextId += 1
	local entry = { done = false, reply = nil :: any }
	self._pending[id] = entry
	self._channel:FireClient(client.player, { kind = "command", id = id, name = name, args = args })
	-- The client's own wait is `timeout`; this one also covers the trip and a reply's frame.
	local deadline = os.clock() + (timeout or self._actionTimeout) + 10
	while not entry.done and os.clock() < deadline do
		if self._left[client.player] then
			self._pending[id] = nil
			failure(`client {client.index} ({client.player.Name}) left during {name}`)
		end
		RunService.Heartbeat:Wait()
	end
	self._pending[id] = nil
	if not entry.done then
		failure(`client {client.index} did not answer {name} in time`)
	end
	local reply = entry.reply
	if not reply.ok then
		failure(`client {client.index}: {reply.error}`, reply.snapshot)
	end
	if name == "assert" and not reply.value.pass then
		local screen = nil
		local captured, outline = pcall(function()
			return client:snapshot()
		end)
		if captured then
			screen = outline
		end
		failure(`client {client.index}: {reply.value.message}`, screen)
	end
	return reply.value
end

-- The spec line a failure came from, read from the traceback.
local function lineIn(trace: string, moduleName: string): number?
	for line in string.gmatch(trace, "[^\n]+") do
		local found = string.match(line, `{string.gsub(moduleName, "%p", "%%%0")}:(%d+)`)
		if found then
			return tonumber(found)
		end
	end
	return nil
end

type Caught = { problem: any, trace: string }

local function protect(fn: () -> ()): (boolean, Caught?)
	local caught: Caught? = nil
	local ok = xpcall(fn, function(problem)
		caught = { problem = problem, trace = debug.traceback(nil, 2) }
		return nil
	end)
	return ok, caught
end

local function describeProblem(caught: Caught): (string, string?)
	local problem = caught.problem
	if Expect.isFailure(problem) then
		return problem.message, problem.snapshot
	end
	return `{tostring(problem)}\n{caught.trace}`, nil
end

-- Runs `fn` on its own thread for at most `timeout` seconds.
local function runWithTimeout(fn: () -> (), timeout: number): (boolean, Caught?)
	local finished = false
	local ok, caught = true, nil
	local thread = task.spawn(function()
		ok, caught = protect(fn)
		finished = true
	end)
	local deadline = os.clock() + timeout
	while not finished and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	if not finished then
		pcall(task.cancel, thread)
		return false, { problem = { playthroughFailure = true, message = `timed out after {timeout}s` }, trace = "" }
	end
	return ok, caught
end

local function resolve(root: Instance, path: { string }): Instance
	local node = root
	for _, name in path do
		node = node:WaitForChild(name, 10) :: Instance
		assert(node, `spec path {table.concat(path, "/")} is missing from the place`)
	end
	return node
end

-- Entry point of the server harness. `folder` is ReplicatedStorage.Playthrough.
function Server.run(folder: Instance)
	local args = StudioTestService:GetTestArgs()
	if type(args) ~= "table" or args.playthrough ~= true then
		return
	end
	local started = os.clock()
	local result: FileResult = { file = args.file, tests = {}, logs = {}, seconds = 0 }

	local function log(source: string, level: string, message: string)
		if #result.logs < MAX_LOGS then
			table.insert(
				result.logs,
				{ source = source, level = level, message = string.sub(message, 1, 2000), at = os.clock() - started }
			)
		end
	end
	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError then
			log("server", "error", message)
		elseif kind == Enum.MessageType.MessageWarning then
			log("server", "warning", message)
		end
	end)

	local channel = Instance.new("RemoteEvent")
	channel.Name = "Channel"
	local session: Session = setmetatable({
		clients = {},
		_channel = channel,
		_pending = {},
		_nextId = 1,
		_actionTimeout = DEFAULT_ACTION_TIMEOUT,
		_specPath = args.spec,
		_steps = {},
		_left = {},
	}, Session) :: any

	channel.OnServerEvent:Connect(function(player, message)
		if type(message) ~= "table" then
			return
		end
		if message.kind == "ready" then
			for _, existing in session.clients do
				if existing.player == player then
					return
				end
			end
			local handle =
				setmetatable({ player = player, index = #session.clients + 1, _session = session }, ClientHandle) :: any
			table.insert(session.clients, handle)
		elseif message.kind == "reply" then
			local entry = session._pending[message.id]
			if entry then
				entry.reply = message
				entry.done = true
			end
		elseif message.kind == "log" then
			local index = "?"
			for _, handle in session.clients do
				if handle.player == player then
					index = tostring(handle.index)
				end
			end
			log(`client {index}`, tostring(message.level), tostring(message.message))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		session._left[player] = true
	end)
	channel.Parent = folder

	local function finish()
		result.seconds = os.clock() - started
		StudioTestService:EndTest(result)
	end

	local module = resolve(folder:WaitForChild("Root"), args.spec)
	local loaded, definition = pcall(require, module)
	if not loaded or type(definition) ~= "table" or definition.kind ~= "PlaythroughSpec" then
		result.error = if loaded
			then "the spec module does not return Playthrough.spec(...)"
			else `the spec failed to load: {definition}`
		return finish()
	end
	local options: Spec.Options = definition.options
	folder:SetAttribute("ShowChat", options.showChat == true)
	session._actionTimeout = options.actionTimeout or DEFAULT_ACTION_TIMEOUT
	local collectedOk, collected = pcall(Spec.collect, definition)
	if not collectedOk then
		result.error = `the spec body failed: {collected}`
		return finish()
	end

	local joined, joinProblem: any = pcall(waitForClients, session, options.clients or 1, JOIN_TIMEOUT)
	if not joined then
		result.error = tostring(joinProblem)
		return finish()
	end

	local moduleName = module:GetFullName()
	local hasOnly = false
	for _, case in collected.tests do
		hasOnly = hasOnly or case.options.only == true
	end
	local grep: string? = args.grep

	local beforeAllProblem: string? = nil
	for _, hook in collected.hooks.beforeAll do
		local ok, caught = runWithTimeout(function()
			hook(session)
		end, options.timeout or DEFAULT_TEST_TIMEOUT)
		if not ok and caught then
			beforeAllProblem = `beforeAll failed: {describeProblem(caught)}`
			break
		end
	end

	for _, case in collected.tests do
		local test: TestResult = { name = case.name, status = "passed", seconds = 0, steps = {}, logs = {} }
		table.insert(result.tests, test)
		local selected = (not hasOnly or case.options.only)
			and not case.options.skip
			and (grep == nil or string.find(string.lower(case.name), string.lower(grep), 1, true) ~= nil)
		if not selected then
			test.status = "skipped"
			continue
		end
		if beforeAllProblem then
			test.status = "failed"
			test.error = beforeAllProblem
			continue
		end
		session._steps = test.steps
		local logsBefore = #result.logs
		local testStarted = os.clock()
		local timeout = case.options.timeout or options.timeout or DEFAULT_TEST_TIMEOUT
		local ok, caught = runWithTimeout(function()
			for _, hook in collected.hooks.beforeEach do
				hook(session)
			end
			case.fn(session)
		end, timeout)
		for _, hook in collected.hooks.afterEach do
			local hookOk, hookCaught = runWithTimeout(function()
				hook(session)
			end, timeout)
			if ok and not hookOk then
				ok, caught = hookOk, hookCaught
			end
		end
		test.seconds = os.clock() - testStarted
		for index = logsBefore + 1, #result.logs do
			table.insert(test.logs, result.logs[index])
		end
		if not ok and caught then
			test.status = "failed"
			test.error, test.snapshot = describeProblem(caught)
			test.line = lineIn(caught.trace, moduleName)
		elseif options.failOnErrors then
			for _, entry in test.logs do
				-- Roblox's own scripts (CoreGui, chat, the player list) log errors of their own in
				-- a test session, prefixed "[Roblox]"; they are kept in the logs but are not the game's.
				if entry.level == "error" and string.sub(entry.message, 1, 8) ~= "[Roblox]" then
					test.status = "failed"
					test.error = `the game logged an error ({entry.source}): {entry.message}`
					break
				end
			end
		end
	end

	for _, hook in collected.hooks.afterAll do
		runWithTimeout(function()
			hook(session)
		end, options.timeout or DEFAULT_TEST_TIMEOUT)
	end
	finish()
end

return Server
