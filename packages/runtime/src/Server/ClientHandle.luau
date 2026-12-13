--!strict
-- A connected player, as tests see it: `session:client(1)`. Every method that touches the screen
-- is a command to that player's client harness, sent and awaited through the session.

local Players = game:GetService("Players")
local Expect = require("../Shared/Assertions/Expect")
local Fuzz = require("./Fuzz")
local Locator = require("../Shared/Locator")
local Network = require("../Roblox/Network")
local Protocol = require("../Shared/Protocol")
local Spec = require("../Shared/Spec/Spec")

local ClientHandle = {}
ClientHandle.__index = ClientHandle

-- How long a player has to leave the test after `leave`.
local LEAVE_TIMEOUT = 30

export type ClientHandle = typeof(setmetatable(
	{} :: {
		player: Player,
		index: number,
		_session: any, -- the Session; typed any because Session requires this module
	},
	ClientHandle
))

function ClientHandle.new(session: any, player: Player, index: number): ClientHandle
	return setmetatable({ player = player, index = index, _session = session }, ClientHandle)
end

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

-- What the player sees, as an outline of the interface (see Client/Query/Snapshot.luau).
function ClientHandle.snapshot(self: ClientHandle): string
	return self:_send("snapshot", {})
end

-- Runs a client function (Playthrough.clientFunction) on this client; returns its results.
function ClientHandle.call(self: ClientHandle, fn: Spec.ClientFunction, ...: any): ...any
	assert(type(fn) == "table" and fn.kind == "PlaythroughClientFunction", "call expects a Playthrough.clientFunction")
	local results = self:_send("call", { spec = self._session._specPath, name = fn.name, params = table.pack(...) })
	return table.unpack(results, 1, results.n)
end

-- Fires a RemoteEvent from this client, as a modified client could: to test the server's checks.
-- `remote` is the full path ("ReplicatedStorage.Remotes.Buy") or a Name only one remote has.
function ClientHandle.fireServer(self: ClientHandle, remote: string, ...: any)
	self:_send("fireServer", { remote = remote, args = table.pack(...) })
end

export type FuzzOptions = {
	args: { any }?, -- a valid call, as the interface sends it; each argument in turn goes hostile
	unchanged: (() -> any) | false | nil, -- what no fire may change; default: leaderstats and attributes
	settle: number?, -- seconds the server gets to act on a fire after it arrives (default 0.1)
}

export type FuzzFinding = { case: string, problem: string }

-- Fires a RemoteEvent from this client with hostile arguments, as an exploiter would, and fails
-- when a fire makes the server log an error or changes what must not change (by default this
-- player's leaderstats and attributes). Returns how many fires it made and what each broke.
function ClientHandle.fuzzServer(
	self: ClientHandle,
	remote: string,
	options: FuzzOptions?
): { fired: number, skipped: number, findings: { FuzzFinding } }
	Network.find(remote) -- a missing or ambiguous name fails here, not on the client
	local session = self._session
	local settle = (options and options.settle) or 0.1
	local unchanged = if options and options.unchanged ~= nil then options.unchanged else nil
	local function watched(): any
		if unchanged == false then
			return nil
		elseif unchanged then
			return (unchanged :: () -> any)()
		end
		return Fuzz.holdings(self.player)
	end
	local others: { Instance } = {}
	for _, handle in session.clients do
		if handle ~= self then
			table.insert(others, handle.player)
			if handle.player.Character then
				table.insert(others, handle.player.Character)
			end
		end
	end
	local cases = Fuzz.cases(options and options.args, Fuzz.values(others))
	local findings: { FuzzFinding } = {}
	local logs: { Protocol.LogEntry } = session._logs
	local skipped = 0
	for _, case in cases do
		local before = watched()
		local logged = #logs
		local network = session._network
		local arrived = if network then #network.events else 0
		-- A value Roblox will not carry to the client (too deep, too large) is skipped, not a finding.
		if not pcall(self._send, self, "fireServer", { remote = remote, args = case.args }) then
			skipped += 1
			continue
		end
		-- Wait for the event to reach the server (when recording), then give its handler time.
		local deadline = os.clock() + 2
		while network and #network.events == arrived and os.clock() < deadline do
			task.wait()
		end
		task.wait(if network then settle else settle + 0.2)
		for index = logged + 1, #logs do
			local entry = logs[index]
			if entry.level == "error" and entry.source == "server" and not Protocol.isRobloxMessage(entry.message) then
				table.insert(findings, { case = case.label, problem = `the server logged an error: {entry.message}` })
				break
			end
		end
		local after = watched()
		if after ~= before then
			table.insert(findings, { case = case.label, problem = `changed {tostring(before)} → {tostring(after)}` })
		end
	end
	if #findings > 0 then
		local lines = {}
		for index = 1, math.min(#findings, 10) do
			table.insert(lines, `  {findings[index].case}: {findings[index].problem}`)
		end
		if #findings > 10 then
			table.insert(lines, `  and {#findings - 10} more`)
		end
		Expect.fail(
			`{remote} trusts a modified client: {#findings} of {#cases} fires broke something\n{table.concat(
				lines,
				"\n"
			)}`
		)
	end
	return { fired = #cases - skipped, skipped = skipped, findings = findings }
end

-- Invokes a RemoteFunction from this client and returns what the server returned.
function ClientHandle.invokeServer(self: ClientHandle, remote: string, ...: any): ...any
	local results = self:_send("invokeServer", { remote = remote, args = table.pack(...) })
	return table.unpack(results, 1, results.n)
end

-- The remote events the server sent this client since the test started, of one remote or all;
-- `at` is seconds into the test.
function ClientHandle.remoteEvents(self: ClientHandle, name: string?): { any }
	local since = self._session._testStarted
	local events = self:_send("remoteEvents", { name = name, since = since })
	for _, event in events do
		event.at -= since
	end
	return events
end

-- Seconds a walk may take before moveTo gives up, unless the call says otherwise.
local WALK_TIMEOUT = 15

-- Walks this player's character to a Vector3, a part, a model or an attachment, the way a player
-- would (Humanoid:MoveTo on their client), and fails if it does not get there.
function ClientHandle.moveTo(self: ClientHandle, target: Vector3 | Instance, options: { timeout: number? }?)
	local timeout = (options and options.timeout) or WALK_TIMEOUT
	self:_send("moveTo", { target = target, timeout = timeout }, timeout)
end

-- Triggers a ProximityPrompt as a player holding its key does: waits until the character is
-- close enough and the prompt is enabled, holds it for its HoldDuration, and waits for Triggered.
function ClientHandle.triggerPrompt(self: ClientHandle, prompt: ProximityPrompt, options: { timeout: number? }?)
	local timeout = (options and options.timeout) or self:_actionTimeout()
	self:_send("triggerPrompt", { prompt = prompt, timeout = timeout }, timeout + prompt.HoldDuration + 1)
end

-- Clicks a part where this player's camera shows it (a ClickDetector, or anything that reads the
-- mouse); fails when the part is off screen or behind something.
function ClientHandle.clickPart(self: ClientHandle, part: BasePart, options: { button: string? }?)
	self:_send("clickPart", { part = part, button = options and options.button })
end

-- Disconnects this player from the test and waits until the server sees them leave.
function ClientHandle.leave(self: ClientHandle)
	self:_send("leave", {})
	local deadline = os.clock() + LEAVE_TIMEOUT
	while self.player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	assert(self.player.Parent ~= Players, `{self.player.Name} did not leave the test`)
end

return ClientHandle
