--!strict
-- The world's spatial queries in a stage, on Workspace and every WorldRoot (a WorldModel) over the
-- BaseParts under it, and the collision groups they filter by. Keeps: Raycast (a RaycastResult:
-- Instance, Position, Normal, Distance, Material); Blockcast and Spherecast (a part the cast starts
-- inside is not reported, as on Roblox, nor one a ray starts inside); GetPartBoundsInBox and
-- GetPartBoundsInRadius (by each part's world bounding box); GetPartsInPart (by the parts' shapes);
-- RaycastParams and OverlapParams: FilterType and FilterDescendantsInstances, CollisionGroup,
-- RespectCanCollide, MaxParts, and a part with CanCollide and CanQuery both off is never found;
-- collision groups on WorldRoot and PhysicsService (Register, Unregister, IsRegistered,
-- GetRegistered, GetMax: 32, SetCollidable, AreCollidable); and stage:physics, a move made by
-- physics: no change events (Roblox fires neither Changed nor GetPropertyChangedSignal for one),
-- Touched and TouchEnded on both parts as contact starts and ends (CanTouch on both, not both
-- Anchored, in Workspace).
-- Geometry: a Part whose Shape is Ball is its sphere; every other part (blocks, cylinders, wedges,
-- MeshParts, unions) is its box, its CFrame and Size. Overlap counts touching. Does not claim
-- terrain (IgnoreWater has no water to ignore), a physics simulation, Shapecast, the older FindPartOnRay
-- family, Roblox's length limits on a cast, or exactly where a Blockcast touches a box (Position
-- is the point of the hit box nearest the cast's center as it touches).

local roblox: any = require("@lune/roblox")
local Engine = require("../engine")
local datatypes = require("../datatypes")

local MAX_GROUPS = 32
local PHYSICAL = { CFrame = true, Position = true, AssemblyLinearVelocity = true, AssemblyAngularVelocity = true }
local PHYSICAL_LIST = "CFrame, Position, AssemblyLinearVelocity and AssemblyAngularVelocity"
local RESULT = table.freeze({ __type = "RaycastResult" })
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- A part's shape: a box, or a ball when `radius` is set (then `half` is its box).
type Shape = { cf: any, half: any, radius: number? }

local function shapeOf(part: any): Shape
	if part:IsA("Part") and part.Shape == roblox.Enum.PartType.Ball then
		local size = part.Size
		local radius = math.min(size.X, size.Y, size.Z) / 2
		return { cf = part.CFrame, half = Vector3.one * radius, radius = radius }
	end
	return { cf = part.CFrame, half = part.Size / 2 }
end

-- How far a box reaches along `axis` from its center.
local function reach(cf: any, half: any, axis: any): number
	return half.X * math.abs(cf.RightVector:Dot(axis))
		+ half.Y * math.abs(cf.UpVector:Dot(axis))
		+ half.Z * math.abs(cf.LookVector:Dot(axis))
end

-- A part's world bounding box.
local function boundsOf(part: any): Shape
	local shape = shapeOf(part)
	local half = Vector3.new(
		reach(shape.cf, shape.half, Vector3.xAxis),
		reach(shape.cf, shape.half, Vector3.yAxis),
		reach(shape.cf, shape.half, Vector3.zAxis)
	)
	return { cf = CFrame.new(shape.cf.Position), half = half }
end

local function closestOnBox(point: any, box: Shape): any
	local cf, half = box.cf, box.half
	local l = cf:PointToObjectSpace(point)
	return cf:PointToWorldSpace(
		Vector3.new(
			math.clamp(l.X, -half.X, half.X),
			math.clamp(l.Y, -half.Y, half.Y),
			math.clamp(l.Z, -half.Z, half.Z)
		)
	)
end

-- Box `a` moving by `v` (over t from 0 to 1) against box `b`, by separating axes: the t it first
-- touches and the normal of `b` it meets, or nil when it never does. With `v` zero, t is -inf when
-- they overlap.
local function sweepBoxes(a: Shape, v: any, b: Shape): (number?, any)
	local axesA = { a.cf.RightVector, a.cf.UpVector, a.cf.LookVector }
	local axesB = { b.cf.RightVector, b.cf.UpVector, b.cf.LookVector }
	local axes = { axesA[1], axesA[2], axesA[3], axesB[1], axesB[2], axesB[3] }
	for _, x in axesA do
		for _, y in axesB do
			local cross = x:Cross(y)
			if cross.Magnitude > 1e-6 then
				table.insert(axes, cross.Unit)
			end
		end
	end
	local gap = b.cf.Position - a.cf.Position
	local enter, leave, normal = -math.huge, math.huge, nil
	for _, axis in axes do
		local s, r, speed = gap:Dot(axis), reach(a.cf, a.half, axis) + reach(b.cf, b.half, axis), v:Dot(axis)
		if math.abs(speed) < 1e-9 then
			if math.abs(s) > r then
				return nil
			end
		else
			local first, last = (s - r) / speed, (s + r) / speed
			if first > last then
				first, last = last, first
			end
			if first > enter then
				enter, normal = first, if speed > 0 then -axis else axis
			end
			leave = math.min(leave, last)
			if enter > leave then
				return nil
			end
		end
	end
	return enter, normal
end

-- A ball of `radius` from `center` moving by `v` against a box, stepping by the gap left (never
-- past the touch): the t it touches, or nil when it misses or starts inside.
local function advance(center: any, v: any, radius: number, box: Shape): number?
	local t, speed = 0, v.Magnitude
	for _ = 1, 1000 do
		local at = center + v * t
		local gap = (at - closestOnBox(at, box)).Magnitude - radius
		if gap < 1e-4 then
			return if t > 0 or gap > 0 then t else nil
		end
		t += gap / speed
		if t > 1 then
			break
		end
	end
	return nil
end

-- `cast` (a box, a ball, or a ray: a ball of radius 0) moving by `v` against `target`: the t it
-- touches, the normal there and the point, or nil.
local function sweep(cast: Shape, v: any, target: Shape): (number?, any, any)
	local from, to = cast.cf.Position, target.cf.Position
	if cast.radius and target.radius then
		local r = cast.radius + target.radius
		local offset = from - to
		local a, b, c = v:Dot(v), offset:Dot(v), offset:Dot(offset) - r * r
		local discriminant = b * b - a * c
		if c < 0 or b >= 0 or discriminant < 0 then
			return nil, nil, nil
		end
		local t = (-b - math.sqrt(discriminant)) / a
		local normal = (offset + v * t).Unit
		return t, normal, to + normal * target.radius
	elseif not target.radius and (cast.radius or 0) == 0 then
		local t, normal = sweepBoxes(cast, v, target)
		if t == nil then
			return nil, nil, nil
		end
		return t, normal, closestOnBox(from + v * t, target)
	elseif cast.radius then
		local t = advance(from, v, cast.radius, target)
		if t == nil then
			return nil, nil, nil
		end
		local at = closestOnBox(from + v * t, target)
		return t, (from + v * t - at).Unit, at
	end
	-- A box onto a ball: the ball moves the other way against the box where it starts.
	local radius = target.radius :: number
	local t = advance(to, -v, radius, cast)
	if t == nil then
		return nil, nil, nil
	end
	local normal = (closestOnBox(to - v * t, cast) + v * t - to).Unit
	return t, normal, to + normal * radius
end

local function overlaps(a: Shape, b: Shape): boolean
	if a.radius and b.radius then
		return (a.cf.Position - b.cf.Position).Magnitude <= a.radius + b.radius
	elseif a.radius or b.radius then
		local ball, box = if a.radius then a else b, if a.radius then b else a
		local center = ball.cf.Position
		return (center - closestOnBox(center, box)).Magnitude <= ball.radius :: number
	end
	return sweepBoxes(a, Vector3.zero, b) ~= nil
end

return function(engine: Engine.Engine)
	local membrane = engine.membrane
	local Include = roblox.Enum.RaycastFilterType.Include
	local RAY, OVERLAP = datatypes.globals.RaycastParams.new(), datatypes.globals.OverlapParams.new()

	-- Collision groups by name, each with its id, and the pairs set not to collide.
	local ids: { [string]: number } = { Default = 0 }
	local apart: { [string]: { [string]: true? } } = {}
	local function collides(a: string, b: string): boolean
		return not (apart[a] and apart[a][b])
	end
	local function registered(name: string)
		if ids[name] == nil then
			error(`Collision group "{name}" is not registered`, 3)
		end
	end

	-- The parts under `root` that the params let a query see.
	local function candidates(root: any, params: any): { any }
		local filter = {}
		for _, instance in params.FilterDescendantsInstances do
			table.insert(filter, membrane.real(instance))
		end
		local include = datatypes.real(params.FilterType) == Include
		local found = {}
		for _, part in root:GetDescendants() do
			if
				part:IsA("BasePart")
				and not part:IsA("Terrain")
				and (part.CanCollide or part.CanQuery)
				and (part.CanCollide or not params.RespectCanCollide)
				and collides(part.CollisionGroup, params.CollisionGroup)
			then
				local listed = false
				for _, instance in filter do
					listed = listed or part == instance or part:IsDescendantOf(instance)
				end
				if listed == include then
					table.insert(found, part)
				end
			end
		end
		return found
	end

	local function cast(root: any, shape: Shape, v: any, params: any?): any
		local best, hit, normal, position = math.huge, nil, nil, nil
		for _, part in candidates(membrane.real(root), params or RAY) do
			local t, n, at = sweep(shape, v, shapeOf(part))
			if t and t >= 0 and t <= 1 and t < best then
				best, hit, normal, position = t, part, n, at
			end
		end
		if hit == nil then
			return nil
		end
		return table.freeze(setmetatable({
			Instance = membrane.wrap(hit),
			Position = position,
			Normal = normal,
			Distance = best * v.Magnitude,
			Material = datatypes.standIn(hit.Material),
		}, RESULT))
	end

	local function overlap(root: any, shape: Shape, params: any?, bounds: boolean, except: any?): { any }
		params = params or OVERLAP
		local found = {}
		for _, part in candidates(membrane.real(root), params) do
			if part ~= except and overlaps(shape, if bounds then boundsOf(part) else shapeOf(part)) then
				table.insert(found, part)
				if #found == params.MaxParts then
					break
				end
			end
		end
		return membrane.wrap(found)
	end

	local groups = {
		RegisterCollisionGroup = function(_, name: string)
			if ids[name] then
				return
			end
			local used = {}
			for _, id in ids do
				used[id] = true
			end
			for id = 1, MAX_GROUPS - 1 do
				if not used[id] then
					ids[name] = id
					return
				end
			end
			error(`Could not register collision group "{name}": {MAX_GROUPS} groups are registered`, 2)
		end,
		UnregisterCollisionGroup = function(_, name: string)
			assert(name ~= "Default", "The Default collision group cannot be unregistered")
			ids[name] = nil
			apart[name] = nil
			for _, others in apart do
				others[name] = nil
			end
		end,
		IsCollisionGroupRegistered = function(_, name: string): boolean
			return ids[name] ~= nil
		end,
		GetMaxCollisionGroups = function(): number
			return MAX_GROUPS
		end,
		GetRegisteredCollisionGroups = function(): { any }
			local list = {}
			for name, id in ids do
				local mask = 0
				for other, otherId in ids do
					if collides(name, other) then
						mask = bit32.bor(mask, bit32.lshift(1, otherId))
					end
				end
				table.insert(list, { id = id, mask = mask, name = name })
			end
			table.sort(list, function(a, b)
				return a.id < b.id
			end)
			return list
		end,
		CollisionGroupSetCollidable = function(_, a: string, b: string, collidable: boolean)
			registered(a)
			registered(b)
			for _, ends in { { a, b }, { b, a } } do
				apart[ends[1]] = apart[ends[1]] or {}
				apart[ends[1]][ends[2]] = if collidable then nil else true
			end
		end,
		CollisionGroupsAreCollidable = function(_, a: string, b: string): boolean
			registered(a)
			registered(b)
			return collides(a, b)
		end,
	}
	engine.builtin("PhysicsService", groups)
	engine.builtin("WorldRoot", groups)
	engine.builtin("WorldRoot", {
		Raycast = function(root: any, origin: any, direction: any, params: any?): any
			return cast(root, { cf = CFrame.new(origin), half = Vector3.zero, radius = 0 }, direction, params)
		end,
		Blockcast = function(root: any, cframe: any, size: any, direction: any, params: any?): any
			return cast(root, { cf = cframe, half = size / 2 }, direction, params)
		end,
		Spherecast = function(root: any, position: any, radius: number, direction: any, params: any?): any
			return cast(
				root,
				{ cf = CFrame.new(position), half = Vector3.one * radius, radius = radius },
				direction,
				params
			)
		end,
		GetPartBoundsInBox = function(root: any, cframe: any, size: any, params: any?): { any }
			return overlap(root, { cf = cframe, half = size / 2 }, params, true)
		end,
		GetPartBoundsInRadius = function(root: any, position: any, radius: number, params: any?): { any }
			local ball = { cf = CFrame.new(position), half = Vector3.one * radius, radius = radius }
			return overlap(root, ball, params, true)
		end,
		GetPartsInPart = function(root: any, part: any, params: any?): { any }
			local real = membrane.real(part)
			return overlap(root, shapeOf(real), params, false, real)
		end,
	})

	-- The parts `part` touches, as physics counts contact: parts in Workspace its shape overlaps,
	-- CanTouch on both and not both Anchored, in tree order.
	local function touching(part: any): { any }
		local workspace = engine.game:GetService("Workspace")
		local found = {}
		if not (part.CanTouch and part:IsDescendantOf(workspace)) then
			return found
		end
		local shape = shapeOf(part)
		for _, other in workspace:GetDescendants() do
			if
				other ~= part
				and other:IsA("BasePart")
				and not other:IsA("Terrain")
				and other.CanTouch
				and not (part.Anchored and other.Anchored)
				and overlaps(shape, shapeOf(other))
			then
				table.insert(found, other)
			end
		end
		return found
	end
	local function fireTouches(part: any, now: { any }, other: { any }, event: string)
		for _, item in now do
			if not table.find(other, item) then
				membrane.fire(part, event, item)
				membrane.fire(item, event, part)
			end
		end
	end

	return {
		-- stage:physics: `part` moved as physics moves it, firing no change events, then Touched
		-- and TouchEnded (on both parts) for what it starts and stops touching.
		physics = function(part: any, values: { [string]: any })
			assert(part:IsA("BasePart"), `stage:physics moves a BasePart, not a {part.ClassName}`)
			for key in values do
				assert(PHYSICAL[key], `stage:physics: physics does not move {key}; it moves {PHYSICAL_LIST}`)
			end
			local before = touching(part)
			for key, value in values do
				membrane.write(part, key, value, true, true)
			end
			local after = touching(part)
			fireTouches(part, after, before, "Touched")
			fireTouches(part, before, after, "TouchEnded")
		end,
	}
end
