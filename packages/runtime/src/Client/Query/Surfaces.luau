--!strict
-- Client side: where an element of a SurfaceGui or a BillboardGui shows on the screen. Their
-- elements report positions on their own canvas (0,0 at its top-left corner, AbsoluteSize its
-- size), so a rect on the canvas is placed on the part's face or around the billboard's spot in
-- the world, then projected through the camera. The result is the rect's bounding box in GUI
-- space, like a ScreenGui element's, so the rest of Query and Actions treat both alike.

local Players = game:GetService("Players")

local Surfaces = {}

type Rect = { min: Vector2, max: Vector2 }

-- Each face, in the part's own axes: its normal, the canvas's right and the canvas's up, seen
-- from outside the face. Measured in Studio (Back, Top, Bottom); on every face right x up = normal.
local FACES: { [Enum.NormalId]: { normal: Vector3, right: Vector3, up: Vector3 } } = {
	[Enum.NormalId.Back] = { normal = Vector3.zAxis, right = Vector3.xAxis, up = Vector3.yAxis },
	[Enum.NormalId.Front] = { normal = -Vector3.zAxis, right = -Vector3.xAxis, up = Vector3.yAxis },
	[Enum.NormalId.Right] = { normal = Vector3.xAxis, right = -Vector3.zAxis, up = Vector3.yAxis },
	[Enum.NormalId.Left] = { normal = -Vector3.xAxis, right = Vector3.zAxis, up = Vector3.yAxis },
	[Enum.NormalId.Top] = { normal = Vector3.yAxis, right = -Vector3.zAxis, up = -Vector3.xAxis },
	[Enum.NormalId.Bottom] = { normal = -Vector3.yAxis, right = -Vector3.zAxis, up = Vector3.xAxis },
}

local function name(instance: Instance): string
	return instance:GetFullName()
end

-- What is between the camera and `point`, other than `target` and the player's own character.
local function blocker(point: Vector3, target: Instance?): Instance?
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	local ignored: { Instance } = {}
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	if character then
		table.insert(ignored, character)
	end
	if target then
		table.insert(ignored, target)
	end
	parameters.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(origin, (point - origin) * 0.999, parameters)
	return if hit then hit.Instance else nil
end

local function bounds(points: { Vector2 }): Rect
	local min, max = points[1], points[1]
	for _, point in points do
		min = Vector2.new(math.min(min.X, point.X), math.min(min.Y, point.Y))
		max = Vector2.new(math.max(max.X, point.X), math.max(max.Y, point.Y))
	end
	return { min = min, max = max }
end

local function onScreen(point: Vector3): (Vector2?, boolean)
	local projected, visible = workspace.CurrentCamera:WorldToScreenPoint(point)
	if projected.Z <= 0 then
		return nil, false
	end
	return Vector2.new(projected.X, projected.Y), visible
end

local function surfaceRect(layer: SurfaceGui, rect: Rect): (Rect?, string?)
	local adornee = layer.Adornee or layer.Parent
	if not adornee or not adornee:IsA("BasePart") then
		return nil, `is in {layer.Name}, a SurfaceGui with no part (set its Adornee)`
	end
	local face = FACES[layer.Face]
	local cframe, size = adornee.CFrame, adornee.Size
	local half = size / 2
	local normal = cframe:VectorToWorldSpace(face.normal)
	local right = cframe:VectorToWorldSpace(face.right)
	local up = cframe:VectorToWorldSpace(face.up)
	-- The face's width and height along the canvas's right and up.
	local width = math.abs(face.right:Dot(size))
	local height = math.abs(face.up:Dot(size))
	local centre = cframe.Position + normal * math.abs(face.normal:Dot(half))
	local camera = workspace.CurrentCamera
	if normal:Dot(camera.CFrame.Position - centre) <= 0 then
		return nil, `is on the {layer.Face.Name} face of {name(adornee)}, turned away from the camera`
	end
	local canvas = layer.AbsoluteSize
	local function world(point: Vector2): Vector3
		local u = point.X / canvas.X - 0.5
		local v = point.Y / canvas.Y - 0.5
		return centre + right * (u * width) - up * (v * height)
	end
	local corners = {}
	for _, point in { rect.min, Vector2.new(rect.max.X, rect.min.Y), rect.max, Vector2.new(rect.min.X, rect.max.Y) } do
		local projected = onScreen(world(point))
		if not projected then
			return nil, "is behind the camera"
		end
		table.insert(corners, projected)
	end
	local middle = world((rect.min + rect.max) / 2)
	local _, visible = onScreen(middle)
	if not visible then
		return nil, "is off screen"
	end
	local inTheWay = blocker(middle + normal * 0.05, adornee)
	if inTheWay then
		return nil, `is behind {name(inTheWay)}`
	end
	return bounds(corners), nil
end

local function billboardRect(layer: BillboardGui, rect: Rect): (Rect?, string?)
	local adornee = layer.Adornee or layer.Parent
	local position: Vector3
	local holder: Instance? -- what a ray to the billboard may pass through: its own part or model
	if adornee and adornee:IsA("BasePart") then
		position, holder = adornee.Position, adornee
	elseif adornee and adornee:IsA("Attachment") then
		position, holder = adornee.WorldPosition, adornee.Parent
	elseif adornee and adornee:IsA("Model") then
		position, holder = adornee:GetPivot().Position, adornee
	else
		return nil, `is in {layer.Name}, a BillboardGui with nothing to show on (set its Adornee)`
	end
	local camera = workspace.CurrentCamera
	local spot = position + layer.StudsOffsetWorldSpace + camera.CFrame:VectorToWorldSpace(layer.StudsOffset)
	if (spot - camera.CFrame.Position).Magnitude > layer.MaxDistance then
		return nil, `is farther than {layer.Name}'s MaxDistance ({layer.MaxDistance} studs)`
	end
	local centre, visible = onScreen(spot)
	if not centre or not visible then
		return nil, "is off screen"
	end
	-- The billboard's size on screen: its offset in pixels plus its scale in studs, projected.
	local across = onScreen(spot + camera.CFrame.RightVector)
	local perStud = if across then (across - centre).Magnitude else 0
	local size = layer.Size
	local shown = Vector2.new(size.X.Offset + size.X.Scale * perStud, size.Y.Offset + size.Y.Scale * perStud)
	local canvas = layer.AbsoluteSize
	if canvas.X <= 0 or canvas.Y <= 0 then
		return nil, `is in {layer.Name}, which has no size`
	end
	local scale = Vector2.new(shown.X / canvas.X, shown.Y / canvas.Y)
	local topLeft = centre - shown / 2
	if not layer.AlwaysOnTop then
		local inTheWay = blocker(spot, holder)
		if inTheWay then
			return nil, `is behind {name(inTheWay)}`
		end
	end
	return { min = topLeft + rect.min * scale, max = topLeft + rect.max * scale }, nil
end

-- A rect on `layer`'s canvas as it shows on the screen, or nil and why a player cannot see it.
function Surfaces.toScreen(layer: LayerCollector, rect: Rect): (Rect?, string?)
	if layer:IsA("SurfaceGui") then
		return surfaceRect(layer, rect)
	elseif layer:IsA("BillboardGui") then
		return billboardRect(layer, rect)
	end
	return nil, `is inside a {layer.ClassName}`
end

return Surfaces
