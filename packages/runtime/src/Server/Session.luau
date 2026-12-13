--!strict
-- The session a test receives: the spec's players (`session:client(1)`), players added during a
-- test, waiting on the server's own state, named steps, and the command channel to each
-- player's client harness.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StudioTestService = game:GetService("StudioTestService")
local ClientHandle = require("./ClientHandle")
local DataStores = require("./DataStores")
local Expect = require("../Shared/Assertions/Expect")
local Leaks = require("../Shared/Leaks")
local Network = require("../Roblox/Network")
local Protocol = require("../Shared/Protocol")
local Trace = require("../Shared/Trace")

local Session = {}
Session.__index = Session

Session.JOIN_TIMEOUT = 90

-- Extra seconds the server waits for a reply beyond the client's own wait: the trip both ways.
local REPLY_MARGIN = 10

export type Session = typeof(setmetatable(
	{} :: {
		clients: { ClientHandle.ClientHandle },
		_channel: RemoteEvent,
		_pending: { [number]: { done: boolean, reply: Protocol.Reply? } },
		_nextId: number,
		_actionTimeout: number,
		_specPath: { string },
		_steps: { Protocol.StepTiming },
		_left: { [Player]: boolean },
		_joinOrder: { [Player]: number },
		_ordered: number, -- clients already numbered in join order
		_network: Network.Recorder?,
		_testStarted: number,
		_handedOut: { [string]: number },
		_trace: { Protocol.TraceEntry }?, -- this test's commands, when tracing
		_traceDropped: number,
		_traceStarted: number,
		_logs: { Protocol.LogEntry }, -- the run's log so far, for fuzzServer to see what a fire broke
	},
	Session
))

-- A session over `channel`; it starts listening at once, so call it before the channel is
-- parented where clients find it.
function Session.new(
	channel: RemoteEvent,
	specPath: { string },
	onLog: (source: string, level: string, message: string) -> (),
	logs: { Protocol.LogEntry }?
): Session
	local self: Session = setmetatable({
		clients = {},
		_channel = channel,
		_pending = {},
		_nextId = 1,
		_actionTimeout = 5,
		_specPath = specPath,
		_steps = {},
		_left = {},
		_joinOrder = {},
		_ordered = 0,
		_network = nil,
		_testStarted = 0,
		_handedOut = {},
		_trace = nil,
		_traceDropped = 0,
		_traceStarted = 0,
		_logs = logs or {},
	}, Session) :: any

	channel.OnServerEvent:Connect(function(player, message)
		if type(message) ~= "table" then
			return
		end
		if message.kind == "ready" then
			if self:_handleOf(player) == nil then
				table.insert(self.clients, ClientHandle.new(self, player, #self.clients + 1))
			end
		elseif message.kind == "reply" then
			local entry = self._pending[message.id]
			if entry then
				entry.reply = message
				entry.done = true
			end
		elseif message.kind == "log" then
			local handle = self:_handleOf(player)
			local log = message :: Protocol.Log
			onLog(`client {if handle then handle.index else "?"}`, tostring(log.level), tostring(log.message))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._left[player] = true
	end)
	-- client(n) is the nth player to join, not the nth whose harness was ready first: windows open
	-- in any order, and a spec that seeds Player1's save must get Player1 as client(1).
	local joined = 0
	local function noteJoin(player: Player)
		if not self._joinOrder[player] then
			joined += 1
			self._joinOrder[player] = joined
		end
	end
	Players.PlayerAdded:Connect(noteJoin)
	for _, player in Players:GetPlayers() do
		noteJoin(player)
	end
	return self
end

function Session._handleOf(self: Session, player: Player): ClientHandle.ClientHandle?
	for _, handle in self.clients do
		if handle.player == player then
			return handle
		end
	end
	return nil
end

-- The nth player to join (1-based).
function Session.client(self: Session, index: number): ClientHandle.ClientHandle
	local handle = self.clients[index]
	if not handle then
		error(`there is no client {index}: the session has {#self.clients}; raise the spec's clients option`, 2)
	end
	return handle
end

-- Waits until `count` clients have joined and their harness is ready.
function Session.waitForClients(self: Session, count: number, timeout: number)
	local deadline = os.clock() + timeout
	while #self.clients < count and os.clock() < deadline do
		task.wait()
	end
	if #self.clients < count then
		error(`only {#self.clients} of {count} clients joined within {timeout}s`, 0)
	end
	-- The clients that just became ready, numbered in the order their players joined.
	local fresh = { table.unpack(self.clients, self._ordered + 1, #self.clients) }
	table.sort(fresh, function(a, b)
		return (self._joinOrder[a.player] or math.huge) < (self._joinOrder[b.player] or math.huge)
	end)
	for offset, handle in fresh do
		handle.index = self._ordered + offset
		self.clients[handle.index] = handle
	end
	self._ordered = #self.clients
end

-- Adds players to the running session and returns their handles once their harness is ready.
function Session.addClients(self: Session, count: number): { ClientHandle.ClientHandle }
	assert(count >= 1 and count % 1 == 0, "addClients(count) takes a whole number of at least 1")
	if RunService:IsRunMode() then
		error("a server-only session (clients = 0) cannot add players; give the spec clients = 1 or more", 2)
	end
	local before = #self.clients
	StudioTestService:AddPlayers(count)
	self:waitForClients(before + count, Session.JOIN_TIMEOUT)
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
	return Expect.fail(`{(options and options.message) or "waitFor"}: still false after {timeout}s`)
end

-- A store of the session's in-memory DataStoreService, the one the game saves to in the test build:
-- read what the game saved, or change a save before the game reads it.
function Session.dataStore(_self: Session, name: string, scope: string?): DataStores.Store
	return DataStores.shared():GetDataStore(name, scope)
end

-- A named part of a test; the report lists each step and its time.
function Session.step(self: Session, name: string, body: () -> ())
	local started = os.clock()
	body()
	table.insert(self._steps, { name = name, seconds = os.clock() - started })
end

export type LeakOptions = {
	rounds: number?, -- times the action runs after the warm-up (default 10)
	warmup: number?, -- times it runs first, so caches and first-time setup are not counted (default 2)
	settle: number?, -- seconds after the last round before counting, for Debris and fades (default 1)
}

-- Runs `action` a few times to warm up, counts the instances on the server and on every client,
-- runs it `rounds` more times and counts again. A side whose instances grew by at least one per
-- round leaks: the test fails with the groups that grew most.
function Session.expectNoLeaks(self: Session, action: () -> (), options: LeakOptions?)
	local rounds = (options and options.rounds) or 10
	local warmup = (options and options.warmup) or 2
	local settle = (options and options.settle) or 1
	assert(rounds >= 1, "expectNoLeaks: rounds must be at least 1")
	local function count(): { { side: string, census: Leaks.Census } }
		task.wait(settle)
		local list = { { side = "server", census = Leaks.census(game) } }
		for _, handle in self.clients do
			if not self._left[handle.player] then
				table.insert(list, { side = `client {handle.index}`, census = self:_send(handle, "census", {}) })
			end
		end
		return list
	end
	for _ = 1, warmup do
		action()
	end
	local before = count()
	for _ = 1, rounds do
		action()
	end
	local after = count()
	local problems = {}
	for index, side in after do
		local start = before[index]
		if start and start.side == side.side then
			local growth = Leaks.compare(start.census, side.census)
			if growth.total >= rounds then
				local groups = {}
				for position = 1, math.min(#growth.grew, 5) do
					table.insert(groups, `    {growth.grew[position].group} +{growth.grew[position].by}`)
				end
				table.insert(
					problems,
					`  {side.side}: {growth.total} more instances after {rounds} rounds\n{table.concat(groups, "\n")}`
				)
			end
		end
	end
	if #problems > 0 then
		Expect.fail(`leak: instances kept growing\n{table.concat(problems, "\n")}`)
	end
end

-- A remote event as a test sees it: `at` is seconds since the test started.
export type RecordedEvent = { remote: string, path: string, client: number?, args: { any }, at: number }

local function relative(events: { Network.Event }, since: number): { RecordedEvent }
	local list = {}
	for _, event in events do
		table.insert(list, {
			remote = event.remote,
			path = event.path,
			client = event.client,
			args = event.args,
			at = event.at - since,
		})
	end
	return list
end

-- Starts recording what clients send the server (the harness calls it once the players are in).
function Session.startRecording(self: Session)
	self._network = Network.record(self._channel, function(remote)
		return (remote :: RemoteEvent).OnServerEvent
	end, function(player: Player, ...)
		local handle = self:_handleOf(player)
		return if handle then handle.index else nil, table.pack(...)
	end)
end

-- The remote events clients sent the server since this test started, of one remote (its Name or
-- full path) or all. Each has the remote's name and path, the client's number, the arguments,
-- and `at`, seconds into the test.
function Session.remoteEvents(self: Session, name: string?): { RecordedEvent }
	local network = self._network
	if not network then
		error("remote events are not recorded in this spec (recordRemotes = false)", 2)
	end
	return relative(Network.filter(network.events, self._testStarted, name), self._testStarted)
end

-- Waits for a remote event of a remote and returns it: the first of this test on the first call,
-- the next one on each later call. An event that came in before the call counts, so
-- `click()` then `waitForRemoteEvent` does not miss what the click sent.
function Session.waitForRemoteEvent(self: Session, name: string, options: { timeout: number? }?): RecordedEvent
	local wanted = (self._handedOut[name] or 0) + 1
	local timeout = (options and options.timeout) or self._actionTimeout
	local deadline = os.clock() + timeout
	repeat
		local events = self:remoteEvents(name)
		if #events >= wanted then
			self._handedOut[name] = wanted
			return events[wanted]
		end
		task.wait()
	until os.clock() >= deadline
	return Expect.fail(`no {name} remote event arrived within {timeout}s ({wanted - 1} already seen)`)
end

-- Sends a command to one client and waits for its reply; a refusal or a failed assertion fails
-- the test with the client's screen. When tracing, the command and its outcome are recorded.
function Session._send(
	self: Session,
	client: ClientHandle.ClientHandle,
	name: string,
	args: { [string]: any },
	timeout: number?
): any
	local trace = self._trace
	if trace == nil then
		return self:_exchange(client, name, args, timeout, nil)
	end
	if #trace >= Trace.MAX_ENTRIES then
		self._traceDropped += 1
		return self:_exchange(client, name, args, timeout, nil)
	end
	local started = os.clock()
	local entry: Protocol.TraceEntry = {
		client = client.index,
		command = name,
		detail = Trace.describe(name, args),
		at = started - self._traceStarted,
		seconds = 0,
		ok = true,
	}
	table.insert(trace, entry)
	local ok, value = pcall(self._exchange, self, client, name, args, timeout, entry)
	entry.seconds = os.clock() - started
	if not ok then
		entry.ok = false
		local failure = if Expect.isFailure(value) then value else nil
		entry.error = if failure then failure.message else tostring(value)
		entry.screen = Trace.screen(entry.screen or (failure and failure.snapshot))
		error(value, 0)
	end
	return value
end

function Session._exchange(
	self: Session,
	client: ClientHandle.ClientHandle,
	name: string,
	args: { [string]: any },
	timeout: number?,
	traced: Protocol.TraceEntry?
): any
	if self._left[client.player] or client.player.Parent ~= Players then
		Expect.fail(`client {client.index} ({client.player.Name}) has left the test`)
	end
	local id = self._nextId
	self._nextId += 1
	local entry: { done: boolean, reply: Protocol.Reply? } = { done = false, reply = nil }
	self._pending[id] = entry
	local command: Protocol.Command = {
		kind = "command",
		id = id,
		name = name,
		args = args,
		trace = traced ~= nil and not Trace.WITHOUT_SCREEN[name],
	}
	self._channel:FireClient(client.player, command)
	local deadline = os.clock() + (timeout or self._actionTimeout) + REPLY_MARGIN
	while not entry.done and os.clock() < deadline do
		if self._left[client.player] then
			self._pending[id] = nil
			Expect.fail(`client {client.index} ({client.player.Name}) left during {name}`)
		end
		RunService.Heartbeat:Wait()
	end
	self._pending[id] = nil
	local reply = entry.reply
	if reply and traced then
		traced.screen = Trace.screen(reply.screen)
	end
	if not reply then
		return Expect.fail(`client {client.index} did not answer {name} in time`)
	end
	if not reply.ok then
		Expect.fail(`client {client.index}: {reply.error}`, reply.snapshot)
	end
	if name == "assert" and not reply.value.pass then
		-- Not through _send: this screen is for the failure message, not a command of the test.
		local captured, outline = pcall(self._exchange, self, client, "snapshot", {}, nil, nil)
		Expect.fail(`client {client.index}: {reply.value.message}`, if captured then outline else nil)
	end
	return reply.value
end

return Session
