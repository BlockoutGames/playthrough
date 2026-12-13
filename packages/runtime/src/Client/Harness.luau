--!strict
-- Client harness: runs in each player's client during a Playthrough session. It readies the
-- screen, says it is ready, forwards the game's errors and warnings, and carries out the
-- server's commands (Commands.luau), replying to each; a refusal carries a screen snapshot.

local LogService = game:GetService("LogService")
local Commands = require("./Commands")
local Network = require("../Roblox/Network")
local Protocol = require("../Shared/Protocol")
local Screen = require("./Screen")
local Snapshot = require("./Query/Snapshot")

local Harness = {}

-- Seconds to wait for the server's channel; a session Playthrough started has it well before this.
local CHANNEL_TIMEOUT = 60
local MAX_MESSAGE = 2000

-- Starts the harness in a client. `folder` is ReplicatedStorage.Playthrough.
function Harness.start(folder: Instance)
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	-- The server makes the channel only in a session Playthrough started; in a test place opened
	-- by hand there is none, and the harness stays out of the game's way.
	local channel = folder:WaitForChild(Protocol.CHANNEL, CHANNEL_TIMEOUT) :: RemoteEvent?
	if channel == nil then
		return
	end
	Screen.followChatOption(folder)
	local state: Commands.State = { network = nil }
	local handlers = Commands.new(folder:WaitForChild(Protocol.ROOT), state)

	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning then
			local entry: Protocol.Log = {
				kind = "log",
				level = if kind == Enum.MessageType.MessageError then "error" else "warning",
				message = string.sub(message, 1, MAX_MESSAGE),
			}
			channel:FireServer(entry)
		end
	end)

	channel.OnClientEvent:Connect(function(message)
		if type(message) ~= "table" or message.kind ~= "command" then
			return
		end
		task.spawn(function()
			local handler = handlers[message.name]
			local ok, value = pcall(function()
				assert(handler, `unknown command {message.name}`)
				return handler(message.args)
			end)
			local reply: Protocol.Reply = { kind = "reply", id = message.id, ok = ok, value = nil }
			if ok then
				reply.value = value
				if message.trace then
					local captured, screen = pcall(Snapshot.capture)
					reply.screen = if captured then screen else nil
				end
			else
				reply.error = if type(value) == "string" then value else tostring(value)
				local captured, screen = pcall(Snapshot.capture)
				reply.snapshot = if captured then screen else nil
			end
			channel:FireServer(reply)
		end)
	end)

	Screen.waitForTopbar()
	-- Started now, after the game's own scripts have connected their remotes (see Network.luau).
	if folder:GetAttribute(Protocol.RECORD_REMOTES) ~= false then
		state.network = Network.record(channel, function(remote)
			return (remote :: RemoteEvent).OnClientEvent
		end, function(...)
			return nil, table.pack(...)
		end)
	end
	local ready: Protocol.Ready = { kind = "ready" }
	channel:FireServer(ready)
end

return Harness
