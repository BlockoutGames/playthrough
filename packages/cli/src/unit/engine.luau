--!strict
-- Roblox's datatypes for the modules unit specs load in Lune: Lune's own (@lune/roblox), so
-- Vector3, Vector2, CFrame, Color3, UDim, UDim2, Enum, Instance.new and the rest behave and print
-- as Roblox's do (`typeof` already knows them), and TweenInfo, RaycastParams and
-- DockWidgetPluginGuiInfo, which Lune lacks.
-- Each EnumItem is one value, as on Roblox, so code can key a table by one (Lune makes a new
-- EnumItem each time one is read).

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

-- Roblox's TweenInfo, which Lune lacks: its fields, frozen, with Roblox's defaults. Its metatable
-- names the type, so a second loaded copy of this module knows it too (Playthrough's own specs).
local TWEEN_INFO = table.freeze({ __type = "TweenInfo" })
local TweenInfo = table.freeze({
	new = function(
		time: number?,
		easingStyle: any?,
		easingDirection: any?,
		repeatCount: number?,
		reverses: boolean?,
		delayTime: number?
	): any
		return table.freeze(setmetatable({
			Time = time or 1,
			EasingStyle = easingStyle or roblox.Enum.EasingStyle.Quad,
			EasingDirection = easingDirection or roblox.Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses == true,
			DelayTime = delayTime or 0,
		}, TWEEN_INFO))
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

-- The one EnumItem equal to `item`. In a copy of this module a unit run loaded (a spec's world),
-- the global Enum is the run's own, whose items are the ones specs name: this copy hands those out.
local items: { [string]: any } = {}
local runEnum: any = Enum
function engine.enumItem(item: any): any
	local key = tostring(item)
	local found = items[key]
	if found == nil then
		local enum, name = string.match(key, "^Enum%.([^.]+)%.(.+)$")
		found = if runEnum and enum then runEnum[enum][name] else item
		items[key] = found
	end
	return found
end

local function interned(...: any): ...any
	local values = table.pack(...)
	for index = 1, values.n do
		local value = values[index]
		if typeof(value) == "EnumItem" then
			values[index] = engine.enumItem(value)
		elseif type(value) == "table" then
			values[index] = table.clone(value)
			for key, item in value do
				values[index][key] = if typeof(item) == "EnumItem" then engine.enumItem(item) else item
			end
		end
	end
	return table.unpack(values, 1, values.n)
end

-- Lune's `Enum`, or one of its enums, handing out the one EnumItem of each.
local enums: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
local made: { [string]: any } = {}
local function enumOf(real: any, kind: string): any
	local key = tostring(real)
	if made[key] then
		return made[key]
	end
	local wrapper = setmetatable({}, {
		__index = function(_, name: string): any
			local value = real[name]
			if type(value) == "function" then
				return function(_: any, ...: any): ...any
					return interned(value(real, ...))
				end
			elseif typeof(value) == "Enum" then
				return enumOf(value, "Enum")
			end
			return interned(value)
		end,
		__tostring = function(): string
			return tostring(real)
		end,
	})
	enums[wrapper] = kind
	made[key] = wrapper
	return wrapper
end

-- Roblox's DockWidgetPluginGuiInfo, which Lune lacks: its fields, frozen, for plugin code that
-- makes a dock widget.
local dockInfos: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local DockWidgetPluginGuiInfo = table.freeze({
	new = function(
		dockState: any?,
		enabled: boolean?,
		overrideRestore: boolean?,
		floatX: number?,
		floatY: number?,
		minWidth: number?,
		minHeight: number?
	): any
		local info = table.freeze({
			InitialDockState = dockState or roblox.Enum.InitialDockState.Right,
			InitialEnabled = enabled == true,
			InitialEnabledShouldOverrideRestore = overrideRestore == true,
			FloatingXSize = floatX or 0,
			FloatingYSize = floatY or 0,
			MinWidth = minWidth or 0,
			MinHeight = minHeight or 0,
		})
		dockInfos[info] = true
		return info
	end,
})

-- The datatype name of a value Lune's typeof does not know ("TweenInfo"), or nil.
function engine.typeof(value: any): string?
	-- A raw read: a strict class's metatable errors on a key it lacks. (Each world has its own copy
	-- of this module, so TWEEN_INFO itself cannot be compared.)
	local meta = if type(value) == "table" then getmetatable(value) else nil
	return if type(meta) == "table" and rawget(meta, "__type") == "TweenInfo"
		then "TweenInfo"
		elseif raycastParams[value] then "RaycastParams"
		elseif dockInfos[value] then "DockWidgetPluginGuiInfo"
		else enums[value]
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
engine.globals.DockWidgetPluginGuiInfo = DockWidgetPluginGuiInfo
engine.globals.Enum = enumOf(roblox.Enum, "Enums")
engine.globals.typeof = function(value: any): string
	return engine.typeof(value) or typeof(value)
end

return engine
