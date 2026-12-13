--!strict
-- Network conditions for a spec: `network = "3G"`, or `{ latency = 150, jitter = 40, loss = 0.2 }`
-- for both directions. Resolved to the six values of Studio's network simulator
-- (settings().Network), keyed by their property names; the presets are Studio's own. Pure: Lune
-- tests it.

local Conditions = {}

export type Values = { [string]: number }

export type Custom = { latency: number?, jitter: number?, loss: number? }

-- Delay and jitter go to 500 ms on every Studio build (some allow 1000); loss to 0.5 percent.
Conditions.MAX_DELAY = 500
Conditions.MAX_LOSS = 0.5

local function values(inLatency, inJitter, inLoss, outLatency, outJitter, outLoss): Values
	return {
		InboundNetworkMinDelayMs = inLatency,
		InboundNetworkJitterMs = inJitter,
		InboundNetworkLossPercent = inLoss,
		OutboundNetworkMinDelayMs = outLatency,
		OutboundNetworkJitterMs = outJitter,
		OutboundNetworkLossPercent = outLoss,
	}
end

Conditions.PRESETS = {
	lan = values(8, 0, 0, 8, 0, 0),
	wired = values(25, 3, 0, 25, 3, 0),
	wifi = values(30, 12, 0.2, 30, 15, 0.3),
	["4g"] = values(45, 20, 0.4, 55, 30, 0.5),
	["3g"] = values(150, 70, 0.5, 180, 90, 0.5),
} :: { [string]: Values }

local function checked(name: string, value: number?, max: number, unit: string): number
	if value == nil then
		return 0
	end
	if type(value) ~= "number" or value < 0 or value > max then
		error(`spec option network.{name} must be a number from 0 to {max}{unit}`, 0)
	end
	return value
end

function Conditions.resolve(option: string | Custom): Values
	if type(option) == "string" then
		local preset = Conditions.PRESETS[string.lower(option)]
		if preset == nil then
			error(`unknown network preset {string.format("%q", option)}: LAN, Wired, WiFi, 4G or 3G`, 0)
		end
		return table.clone(preset)
	elseif type(option) == "table" then
		for key in option :: any do
			if key ~= "latency" and key ~= "jitter" and key ~= "loss" then
				error(`spec option network has no key {string.format("%q", tostring(key))}: latency, jitter, loss`, 0)
			end
		end
		local latency = checked("latency", option.latency, Conditions.MAX_DELAY, " ms")
		local jitter = checked("jitter", option.jitter, Conditions.MAX_DELAY, " ms")
		local loss = checked("loss", option.loss, Conditions.MAX_LOSS, " percent")
		return values(latency, jitter, loss, latency, jitter, loss)
	end
	error("spec option network is a preset name or { latency, jitter, loss }", 0)
end

return Conditions
