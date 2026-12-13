--!strict
-- Client side of perf budgets: from `reset` (a test's start) samples every frame's time
-- (Heartbeat's delta), the client's total memory (Stats:GetTotalMemoryUsageMb) and the rate it
-- sends data (Stats.DataSendKbps), and `read` sums them up for Shared/Assertions/Budgets.
-- Memory is counted as growth since the test started: a Studio test client's total includes
-- Studio itself, so only the growth says anything about the game.

local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Budgets = require("../Shared/Assertions/Budgets")

local Monitor = {}

local MAX_FRAMES = 20000 -- about five minutes at 60 frames a second; later frames are not kept

local connection: RBXScriptConnection? = nil
local started = 0
local frames: { number } = {}
local worst, worstAt = 0, 0
local memoryStart, memoryPeak, memoryAt = 0, 0, 0
local sentPeak, sentAt = 0, 0

local function sample(delta: number)
	local at = os.clock() - started
	local ms = delta * 1000
	if #frames < MAX_FRAMES then
		table.insert(frames, ms)
	end
	if ms > worst then
		worst, worstAt = ms, at
	end
	local memory = Stats:GetTotalMemoryUsageMb()
	if memory > memoryPeak then
		memoryPeak, memoryAt = memory, at
	end
	local sent = Stats.DataSendKbps
	if sent > sentPeak then
		sentPeak, sentAt = sent, at
	end
end

function Monitor.reset()
	started = os.clock()
	frames = {}
	worst, worstAt = 0, 0
	memoryStart = Stats:GetTotalMemoryUsageMb()
	memoryPeak, memoryAt = memoryStart, 0
	sentPeak, sentAt = 0, 0
	if connection == nil then
		connection = RunService.Heartbeat:Connect(sample)
	end
end

function Monitor.read(): Budgets.Measured
	return {
		frames = #frames,
		frameTime = Budgets.percentile(frames, 0.95),
		worstFrame = worst,
		worstFrameAt = worstAt,
		memory = memoryPeak - memoryStart,
		memoryAt = memoryAt,
		dataSent = sentPeak,
		dataSentAt = sentAt,
	}
end

return Monitor
