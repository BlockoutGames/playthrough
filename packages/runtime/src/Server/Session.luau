--!strict
-- The session a test receives: the spec's players (`session:client(1)`), players added during a
-- test, waiting on the server's own state, named steps, and the command channel to each
-- player's client harness.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StudioTestService = game:GetService("StudioTestService")
local ClientHandle = require("./ClientHandle")
local Expect = require("../Shared/Expect")
local Protocol = require("../Shared/Protocol")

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
	},
	Session
))

-- A session over `channel`; it starts listening at once, so call it before the channel is
-- parented where clients find it.
function Session.new(
	channel: RemoteEvent,
	specPath: { string },
	onLog: (source: string, level: string, message: string) -> ()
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
			onLog(`client {if handle then handle.index else "?"}`, tostring(message.level), tostring(message.message))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._left[player] = true
	end)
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
		task.wait(0.1)
	end
	if #self.clients < count then
		error(`only {#self.clients} of {count} clients joined within {timeout}s`, 0)
	end
end

-- Adds players to the running session and returns their handles once their harness is ready.
function Session.addClients(self: Session, count: number): { ClientHandle.ClientHandle }
	assert(count >= 1 and count % 1 == 0, "addClients(count) takes a whole number of at least 1")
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

-- A named part of a test; the report lists each step and its time.
function Session.step(self: Session, name: string, body: () -> ())
	local started = os.clock()
	body()
	table.insert(self._steps, { name = name, seconds = os.clock() - started })
end

-- Sends a command to one client and waits for its reply; a refusal or a failed assertion fails
-- the test with the client's screen.
function Session._send(
	self: Session,
	client: ClientHandle.ClientHandle,
	name: string,
	args: { [string]: any },
	timeout: number?
): any
	if self._left[client.player] or client.player.Parent ~= Players then
		Expect.fail(`client {client.index} ({client.player.Name}) has left the test`)
	end
	local id = self._nextId
	self._nextId += 1
	local entry: { done: boolean, reply: Protocol.Reply? } = { done = false, reply = nil }
	self._pending[id] = entry
	local command: Protocol.Command = { kind = "command", id = id, name = name, args = args }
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
	if not reply then
		return Expect.fail(`client {client.index} did not answer {name} in time`)
	end
	if not reply.ok then
		Expect.fail(`client {client.index}: {reply.error}`, reply.snapshot)
	end
	if name == "assert" and not reply.value.pass then
		local captured, outline = pcall(client.snapshot, client)
		Expect.fail(`client {client.index}: {reply.value.message}`, if captured then outline else nil)
	end
	return reply.value
end

return Session
