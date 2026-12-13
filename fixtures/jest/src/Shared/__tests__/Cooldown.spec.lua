-- A spec with Jest's fake timers: the module's task.delay and os.clock follow the fake clock.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest
local beforeEach = JestGlobals.beforeEach

local Cooldown = require(script.Parent.Parent.Cooldown)

describe("Cooldown", function()
	beforeEach(function()
		jest.useFakeTimers()
	end)

	it("recharges after its delay, without waiting", function()
		local cooldown = Cooldown.new(5)
		local onReady = jest.fn()
		expect(cooldown:use(onReady)).toBe(true)
		expect(cooldown:use(onReady)).toBe(false)
		expect(jest.getTimerCount()).toBe(1)

		jest.advanceTimersByTime(4000)
		expect(onReady).never.toHaveBeenCalled()
		expect(cooldown:remaining()).toBeCloseTo(1, 4)

		jest.advanceTimersByTime(1000)
		expect(onReady).toHaveBeenCalledTimes(1)
		expect(cooldown:remaining()).toBe(0)
	end)

	it("runs every pending timer at once", function()
		local cooldown = Cooldown.new(60)
		local onReady = jest.fn()
		cooldown:use(onReady)
		jest.runAllTimers()
		expect(onReady).toHaveBeenCalledTimes(1)
		expect(jest.getTimerCount()).toBe(0)
	end)
end)
