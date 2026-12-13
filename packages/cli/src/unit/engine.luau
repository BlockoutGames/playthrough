--!strict
-- Roblox's datatypes for the modules unit specs load in Lune: Lune's own (@lune/roblox), so
-- Vector3, Vector2, CFrame, Color3, UDim, UDim2, Enum, Instance.new and the rest behave and print
-- as Roblox's do. `typeof` already knows them.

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

-- Every datatype and Enum, by its global name.
engine.globals = {} :: { [string]: any }
for name, value in roblox do
	if type(value) ~= "function" then
		engine.globals[name] = value
	end
end
engine.globals.CFrame = CFrame

return engine
