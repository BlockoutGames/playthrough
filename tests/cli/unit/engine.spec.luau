--!strict
-- Roblox's datatypes for unit specs (packages/cli/src/unit/engine.luau): the CFrame fixes over
-- Lune's and TweenInfo, which Lune lacks.
local Playthrough = require("../../../packages/runtime/src")
local engine = require("../../../packages/cli/src/unit/engine")
local test, expect = Playthrough.test, Playthrough.expect

local CFrame, TweenInfo = engine.globals.CFrame, engine.globals.TweenInfo

return Playthrough.spec(function()
	test("CFrame.lookAt and CFrame.new(at, target) face the target, straight up included", function()
		local at = Vector3.new(1, 2, 3)
		local facing = CFrame.lookAt(at, at + Vector3.new(10, 0, 0))
		expect((facing.LookVector - Vector3.xAxis).Magnitude).toBeLessThan(1e-6)
		expect(facing.Position).toBe(at)
		expect(CFrame.new(at, at + Vector3.new(10, 0, 0))).toBe(facing)
		expect((CFrame.lookAt(at, at + Vector3.new(0, 5, 0)).LookVector - Vector3.yAxis).Magnitude).toBeLessThan(1e-6)
		expect(CFrame.new(1, 2, 3).Position).toBe(at)
	end)

	test("TweenInfo has Roblox's defaults, and its typeof", function()
		local info = TweenInfo.new()
		expect(info.Time).toBe(1)
		expect(info.EasingStyle).toBe(Enum.EasingStyle.Quad)
		expect(info.EasingDirection).toBe(Enum.EasingDirection.Out)
		expect(info.RepeatCount).toBe(0)
		expect(info.Reverses).toBe(false)
		expect(info.DelayTime).toBe(0)
		expect(engine.typeof(info)).toBe("TweenInfo")
		expect(engine.typeof({ Time = 1 })).toBeNil()
	end)
end)
