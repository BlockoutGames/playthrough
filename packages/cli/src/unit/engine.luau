--!strict
-- Roblox's datatypes for the modules unit specs load in Lune: Lune's own (@lune/roblox), so
-- Vector3, Vector2, CFrame, Color3, UDim, UDim2, Enum, Instance.new and the rest behave and print
-- as Roblox's do (`typeof` already knows them), and TweenInfo and RaycastParams, which Lune lacks.

local roblox: any = require("@lune/roblox") -- its typedefs leave the datatypes out

local engine = {}

-- Lune 0.10.5's CFrame.lookAt (and CFrame.new(at, target)) turns the wrong way: its rotation is
-- the inverse of Roblox's. Built from the axes instead, which Lune gets right.
local function lookAt(at: any, target: any, up: any?): any
	local look = (target - at).Unit
	local right = look:Cross(up or roblox.Vector3.yAxis)
	if right.Magnitude < 1e-6 then
		right = roblox.Vector3.xAxis -- looking straight along `up`
	end
	right = right.Unit
	return roblox.CFrame.fromMatrix(at, right, right:Cross(look), -look)
end

local CFrame = setmetatable({
	lookAt = lookAt,
	new = function(...: any): any
		local first, second = ...
		if select("#", ...) == 2 and typeof(first) == "Vector3" and typeof(second) == "Vector3" then
			return lookAt(first, second)
		end
		return roblox.CFrame.new(...)
	end,
}, { __index = roblox.CFrame })

-- Roblox's TweenInfo, which Lune lacks: its fields, frozen, with Roblox's defaults.
local tweenInfos: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local TweenInfo = table.freeze({
	new = function(
		time: number?,
		easingStyle: any?,
		easingDirection: any?,
		repeatCount: number?,
		reverses: boolean?,
		delayTime: number?
	): any
		local info = table.freeze({
			Time = time or 1,
			EasingStyle = easingStyle or roblox.Enum.EasingStyle.Quad,
			EasingDirection = easingDirection or roblox.Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses == true,
			DelayTime = delayTime or 0,
		})
		tweenInfos[info] = true
		return info
	end,
})

-- Roblox's RaycastParams, which Lune lacks: its fields with Roblox's defaults, for code that
-- builds one for a Raycast (which a spec stubs: unit specs have no physics).
local raycastParams: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local RaycastParams = table.freeze({
	new = function(): any
		local params = {
			FilterDescendantsInstances = {},
			FilterType = roblox.Enum.RaycastFilterType.Exclude,
			IgnoreWater = false,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			BruteForceAllSlow = false,
		}
		raycastParams[params] = true
		return params
	end,
})

-- The datatype name of a value Lune's typeof does not know ("TweenInfo"), or nil.
function engine.typeof(value: any): string?
	return if tweenInfos[value] then "TweenInfo" elseif raycastParams[value] then "RaycastParams" else nil
end

-- Every datatype and Enum, by its global name.
engine.globals = {} :: { [string]: any }
for name, value in roblox do
	if type(value) ~= "function" then
		engine.globals[name] = value
	end
end
engine.globals.CFrame = CFrame
engine.globals.TweenInfo = TweenInfo
engine.globals.RaycastParams = RaycastParams
engine.globals.typeof = function(value: any): string
	return engine.typeof(value) or typeof(value)
end

return engine
