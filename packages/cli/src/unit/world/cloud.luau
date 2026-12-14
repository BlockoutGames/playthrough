--!strict
-- What the worlds of one game share, as its servers share Roblox's cloud: one clock and
-- scheduler (time passes for every world at once, and advancing any of them runs every world's
-- frames), the DataStores, MessagingService's topics and MemoryStoreService's structures.
-- Playthrough.cloud() makes one for several worlds; a world given none gets its own.
--
-- Keeps nothing per server: a world joining late sees the cloud's clock as it is. Does not claim
-- Roblox's delivery delays, throttling or outages; a spec makes calls fail with world:stub or
-- world:dataStores().fail.

local DataStores = require("../../../../runtime/src/Server/DataStores")
local Scheduler = require("./scheduler")

local cloud = {}

export type Cloud = {
	scheduler: Scheduler.Scheduler,
	dataStores: DataStores.Service,
	-- MessagingService: each subscribed world's delivery, by topic.
	topics: { [string]: { (message: any) -> () } },
	-- MemoryStoreService: each structure's state, by "<Kind>/<name>".
	memory: { [string]: any },
	-- Each world's frame list, run by every advance.
	frames: { { (dt: number) -> () } },
}

local clouds: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function cloud.new(): Cloud
	local made: Cloud
	local scheduler = Scheduler.new(function(dt: number)
		cloud.frame(made, dt)
	end)
	made = {
		scheduler = scheduler,
		dataStores = DataStores.new(nil, function(): number
			return math.floor(scheduler.unixTime() * 1000)
		end),
		topics = {},
		memory = {},
		frames = {},
	}
	clouds[made] = true
	return setmetatable(made :: any, {
		__metatable = "Cloud",
		__tostring = function()
			return "Cloud"
		end,
	})
end

function cloud.is(value: any): boolean
	return clouds[value] == true
end

-- Every frame of every world on the cloud, in the order they joined.
function cloud.frame(self: Cloud, dt: number)
	for _, frames in table.clone(self.frames) do
		for _, frame in frames do
			frame(dt)
		end
	end
end

return cloud
