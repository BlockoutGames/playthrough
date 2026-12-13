--!strict
local Playthrough = require("../../../../packages/runtime/src")
local Conditions = require("../../../../packages/runtime/src/Shared/Spec/Conditions")
local Spec = require("../../../../packages/runtime/src/Shared/Spec/Spec")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("a preset name gives Studio's six values, whatever its case", function()
		local values = Conditions.resolve("3G")
		expect(values.InboundNetworkMinDelayMs).toBe(150)
		expect(values.OutboundNetworkMinDelayMs).toBe(180)
		expect(values.OutboundNetworkLossPercent).toBe(0.5)
		expect(Conditions.resolve("wifi")).toEqual(Conditions.PRESETS.wifi)
		-- A copy: changing it leaves the preset alone.
		values.InboundNetworkMinDelayMs = 1
		expect(Conditions.PRESETS["3g"].InboundNetworkMinDelayMs).toBe(150)
	end)

	test("a table sets both directions, and what it leaves out is 0", function()
		expect(Conditions.resolve({ latency = 200 })).toEqual({
			InboundNetworkMinDelayMs = 200,
			InboundNetworkJitterMs = 0,
			InboundNetworkLossPercent = 0,
			OutboundNetworkMinDelayMs = 200,
			OutboundNetworkJitterMs = 0,
			OutboundNetworkLossPercent = 0,
		})
	end)

	test("values Studio cannot simulate are refused, not quietly cut", function()
		expect(function()
			Conditions.resolve({ loss = 30 })
		end).toThrow("network.loss must be a number from 0 to 0.5 percent")
		expect(function()
			Conditions.resolve({ latency = 900 })
		end).toThrow("network.latency must be a number from 0 to 500 ms")
		expect(function()
			Conditions.resolve({ lag = 1 } :: any)
		end).toThrow('has no key "lag"')
		expect(function()
			Conditions.resolve("5G")
		end).toThrow('unknown network preset "5G"')
		expect(function()
			Conditions.resolve(3 :: any)
		end).toThrow("a preset name or")
	end)

	test("a spec's network option is resolved when the spec is defined", function()
		local definition = Spec.define({ network = "LAN" }, function() end)
		expect(definition.network).toEqual(Conditions.PRESETS.lan)
		expect(Spec.define(function() end).network).toBeNil()
		expect(function()
			Spec.define({ network = "fast" }, function() end)
		end).toThrow("unknown network preset")
	end)
end)
