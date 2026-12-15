--!strict
-- Roblox's datatypes for the modules unit specs load in Lune: Lune's own (@lune/roblox), so
-- Vector3, Vector2, CFrame, Color3, UDim, UDim2, Enum, Instance.new and the rest behave and print
-- as Roblox's do (`typeof` already knows them), and TweenInfo, RaycastParams and
-- DockWidgetPluginGuiInfo, which Lune lacks.
-- Each EnumItem is one value, as on Roblox, so code can key a table by one (Lune makes a new
-- EnumItem each time one is read). In a world each is a stand-in whose EnumType is the world's
-- Enum, so `item.EnumType == Enum.SortDirection` holds there too; the world's membrane and
-- datatypes give Lune its own item and hand the stand-in back (engine.worldGlobals).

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
local raycastParams: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local dockInfos: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- TweenInfo, RaycastParams and DockWidgetPluginGuiInfo, their default EnumItems through `item`
-- (a world's stand-ins, or Lune's own outside worlds).
local function madeDatatypes(item: (any) -> any): (any, any, any)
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
				EasingStyle = easingStyle or item(roblox.Enum.EasingStyle.Quad),
				EasingDirection = easingDirection or item(roblox.Enum.EasingDirection.Out),
				RepeatCount = repeatCount or 0,
				Reverses = reverses == true,
				DelayTime = delayTime or 0,
			}, TWEEN_INFO))
		end,
	})

	-- Roblox's RaycastParams, which Lune lacks: its fields with Roblox's defaults, for code that
	-- builds one for a Raycast (which a spec stubs: unit specs have no physics).
	local RaycastParams = table.freeze({
		new = function(): any
			local params = {
				FilterDescendantsInstances = {},
				FilterType = item(roblox.Enum.RaycastFilterType.Exclude),
				IgnoreWater = false,
				CollisionGroup = "Default",
				RespectCanCollide = false,
				BruteForceAllSlow = false,
			}
			raycastParams[params] = true
			return params
		end,
	})

	-- Roblox's DockWidgetPluginGuiInfo, which Lune lacks: its fields, frozen, for plugin code that
	-- makes a dock widget.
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
				InitialDockState = dockState or item(roblox.Enum.InitialDockState.Right),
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
	return TweenInfo, RaycastParams, DockWidgetPluginGuiInfo
end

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

-- The kind of each Enum wrapper: "Enums" (Enum itself) or "Enum".
local enums: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any

-- The metatable field `field` of a TweenInfo or a world's EnumItem, read raw (a strict class's
-- metatable errors on a key it lacks), or nil.
local function marked(value: any, field: string): any
	local meta = if type(value) == "table" or type(value) == "userdata" then getmetatable(value) else nil
	return if type(meta) == "table" then rawget(meta, field) else nil
end

-- The value Lune takes for `value`: Lune's own EnumItem for a world's stand-in, else `value`.
function engine.real(value: any): any
	local real = if type(value) == "userdata" then marked(value, "__real") else nil
	return if real ~= nil then real else value
end

-- The datatype name of a value Lune's typeof does not know ("TweenInfo"), or nil.
function engine.typeof(value: any): string?
	local named = marked(value, "__type")
	return if named == "TweenInfo" or named == "EnumItem"
		then named
		elseif raycastParams[value] then "RaycastParams"
		elseif dockInfos[value] then "DockWidgetPluginGuiInfo"
		else enums[value]
end

-- `value` with each EnumItem in it (Lune's or a world's) through `item`: a plain table holding one
-- is copied, keys and cycles too; any other table (a stub's mock, a signal, a RaycastParams) is kept.
local function through(item: (any) -> any, value: any, seen: { [any]: any }): any
	local named = engine.typeof(value)
	if named == "EnumItem" or typeof(value) == "EnumItem" then
		return item(value)
	elseif type(value) ~= "table" or getmetatable(value) ~= nil or named then
		return value
	elseif seen[value] then
		return seen[value]
	end
	local copy, changed = table.clone(value), false
	seen[value] = copy -- a cycle back to `value` holds the copy, which counts as a change
	for key, entry in value do
		local newKey, newEntry = through(item, key, seen), through(item, entry, seen)
		if not rawequal(newKey, key) or not rawequal(newEntry, entry) then
			changed = true
			copy[key] = nil
			copy[newKey] = newEntry
		end
	end
	seen[value] = if changed then copy else value
	return seen[value]
end

-- Each of `...` through `through`.
local function converted(item: (any) -> any, ...: any): ...any
	local values = table.pack(...)
	local seen = {}
	for index = 1, values.n do
		values[index] = through(item, values[index], seen)
	end
	return table.unpack(values, 1, values.n)
end

-- Lune's `Enum`, or one of its enums, handing out the one EnumItem of each through `item`;
-- `made` keeps the wrappers of one kind of item.
local function enumOf(real: any, kind: string, item: (any) -> any, made: { [string]: any }): any
	local key = tostring(real)
	if made[key] then
		return made[key]
	end
	local wrapper = setmetatable({}, {
		__index = function(_, name: string): any
			local value = real[name]
			if type(value) == "function" then
				return function(_: any, ...: any): ...any
					return converted(item, value(real, ...))
				end
			elseif typeof(value) == "Enum" then
				return enumOf(value, "Enum", item, made)
			end
			return converted(item, value)
		end,
		__tostring = function(): string
			return tostring(real)
		end,
	})
	enums[wrapper] = kind
	made[key] = wrapper
	return wrapper
end

-- A world's EnumItem: one stand-in per item, read as Lune's (Name, Value, IsA, tostring), its
-- EnumType the world's Enum. Its metatable names the type and holds Lune's item, so a second
-- loaded copy of this module knows it too (Playthrough's own specs).
local standIns: { [string]: any } = {}
local worldEnum: any
function engine.standIn(item: any): any
	local key = tostring(item)
	local found = standIns[key]
	if found == nil then
		local real = engine.enumItem(item)
		local enumName = string.match(key, "^Enum%.([^.]+)%.")
		found = newproxy(true)
		local meta = getmetatable(found)
		meta.__type = "EnumItem"
		meta.__real = real
		meta.__index = function(_, name: string): any
			if name == "EnumType" then
				return worldEnum[enumName]
			elseif name == "IsA" then -- Roblox's, which Lune's EnumItem lacks
				return function(_: any, enum: string): boolean
					return enum == enumName
				end
			end
			return real[name]
		end
		meta.__tostring = function(): string
			return key
		end
		standIns[key] = found
	end
	return found
end
worldEnum = enumOf(roblox.Enum, "Enums", engine.standIn, {})

-- Values from Lune or from code outside worlds, as a world's code takes them.
local function outward(...: any): ...any
	return converted(engine.standIn, ...)
end

-- Values from a world's code, as Lune and code outside worlds take them.
local function inward(...: any): ...any
	return converted(engine.real, ...)
end
engine.inward = inward
engine.outward = outward

-- Every datatype and Enum, by its global name, as code outside worlds sees them: Lune's EnumItems.
engine.globals = {} :: { [string]: any }
for name, value in roblox do
	if type(value) ~= "function" then
		engine.globals[name] = value
	end
end
engine.globals.CFrame = CFrame
engine.globals.TweenInfo, engine.globals.RaycastParams, engine.globals.DockWidgetPluginGuiInfo = madeDatatypes(
	function(item: any): any
		return item
	end
)
engine.globals.Enum = enumOf(roblox.Enum, "Enums", engine.enumItem, {})
engine.globals.typeof = function(value: any): string
	return engine.typeof(value) or typeof(value)
end

-- The same as a world's code sees them: its Enum's stand-ins, given to Lune as Lune's own items.
-- shortcut: a Lune datatype's own EnumItem fields (font.Weight) stay Lune's; wrap its values if code compares them.
engine.worldGlobals = {} :: { [string]: any }
for name, value in engine.globals do
	engine.worldGlobals[name] = if type(value) == "table"
		then setmetatable({}, {
			__index = function(_, key: string): any
				local field = value[key]
				if type(field) == "function" then
					return function(...: any): ...any
						return outward(field(inward(...)))
					end
				end
				return outward(field)
			end,
		})
		else value
end
engine.worldGlobals.TweenInfo, engine.worldGlobals.RaycastParams, engine.worldGlobals.DockWidgetPluginGuiInfo =
	madeDatatypes(engine.standIn)
engine.worldGlobals.Enum = worldEnum

return engine
