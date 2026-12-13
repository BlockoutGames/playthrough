--!strict
-- The game's errors and warnings during a run, from the server's log and each client's, with
-- the time since the run started. Capped so a noisy game cannot fill the result.

local LogService = game:GetService("LogService")
local Protocol = require("../Shared/Protocol")

local Logs = {}

local MAX_ENTRIES = 500
local MAX_MESSAGE = 2000

export type Logs = { entries: { Protocol.LogEntry }, add: (source: string, level: string, message: string) -> () }

-- Starts recording; the server's own output is captured from LogService at once.
function Logs.start(): Logs
	local started = os.clock()
	local entries: { Protocol.LogEntry } = {}
	local function add(source: string, level: string, message: string)
		if #entries < MAX_ENTRIES then
			table.insert(entries, {
				source = source,
				level = level,
				message = string.sub(message, 1, MAX_MESSAGE),
				at = os.clock() - started,
			})
		end
	end
	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError then
			add("server", "error", message)
		elseif kind == Enum.MessageType.MessageWarning then
			add("server", "warning", message)
		end
	end)
	return { entries = entries, add = add }
end

-- The first error the game itself logged among `entries`, for failOnErrors.
function Logs.firstGameError(entries: { Protocol.LogEntry }): Protocol.LogEntry?
	for _, entry in entries do
		if entry.level == "error" and not Protocol.isRobloxMessage(entry.message) then
			return entry
		end
	end
	return nil
end

return Logs
