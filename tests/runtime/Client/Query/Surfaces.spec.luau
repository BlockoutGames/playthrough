--!strict
-- Where an element of a SurfaceGui or a BillboardGui shows on a client world's screen. The camera
-- is a pinhole at (0, 0, 20) looking down -Z, 500 pixels per unit of depth, stubbed in for the
-- engine's projection; a raycast hits whatever the spec says is in the way.
local Playthrough = require("../../../../packages/runtime/src")
local session = require("../../session")
local test, expect = Playthrough.test, Playthrough.expect

local CENTRE = Vector2.new(640, 331)

-- A client world with the pinhole camera. Returns the world, the Surfaces module and a setter for
-- what a raycast hits.
local function scene(): (any, any, (hit: any) -> ())
	local world = session.screen()
	local camera = world.game.Workspace.CurrentCamera
	camera.CFrame = CFrame.new(0, 0, 20)
	world:stub("Camera", "WorldToScreenPoint", function(self: any, point: Vector3)
		local relative = self.CFrame:PointToObjectSpace(point)
		local depth = -relative.Z
		if depth <= 0 then
			return Vector3.new(0, 0, depth), false
		end
		local x, y = CENTRE.X + relative.X / depth * 500, CENTRE.Y - relative.Y / depth * 500
		return Vector3.new(x, y, depth), x >= 0 and y >= 0 and x <= 1280 and y <= 662
	end)
	local hit: any = nil
	world:stub("Workspace", "Raycast", function()
		return if hit then { Instance = hit } else nil
	end)
	local Surfaces = world:require(`{session.RUNTIME}/Client/Query/Surfaces.luau`)
	return world, Surfaces, function(value: any)
		hit = value
	end
end

local function part(world: any, name: string, cframe: CFrame, size: Vector3): any
	local made = world.Instance.new("Part")
	made.Name = name
	made.CFrame = cframe
	made.Size = size
	made.Parent = world.game.Workspace
	return made
end

local function surface(world: any, adornee: any, face: any): any
	local layer = world.Instance.new("SurfaceGui")
	layer.Name = "Sign"
	layer.Face = face
	layer.Adornee = adornee
	world:set(layer, "AbsoluteSize", Vector2.new(100, 100))
	layer.Parent = world.player.PlayerGui
	return layer
end

local WHOLE = { min = Vector2.zero, max = Vector2.new(100, 100) }

local function close(rect: any, min: Vector2, max: Vector2)
	for _, pair in { { rect.min, min }, { rect.max, max } } do
		expect(pair[1].X).toBeCloseTo(pair[2].X, 1)
		expect(pair[1].Y).toBeCloseTo(pair[2].Y, 1)
	end
end

return Playthrough.spec(function()
	test("a SurfaceGui's canvas is laid on its face and projected through the camera", function()
		local world, Surfaces = scene()
		local sign = part(world, "Board", CFrame.new(), Vector3.new(10, 10, 1))
		local rect = Surfaces.toScreen(surface(world, sign, Enum.NormalId.Back), WHOLE)
		local half = 5 / 19.5 * 500 -- the face is 19.5 studs from the camera
		close(rect, CENTRE - Vector2.new(half, half), CENTRE + Vector2.new(half, half))
		-- The top-left quarter of the canvas is the top-left quarter on screen.
		rect = Surfaces.toScreen(
			surface(world, sign, Enum.NormalId.Back),
			{ min = Vector2.zero, max = Vector2.new(50, 50) }
		)
		close(rect, CENTRE - Vector2.new(half, half), CENTRE)
	end)

	test("a SurfaceGui a player cannot see says why", function()
		local world, Surfaces, block = scene()
		local sign = part(world, "Board", CFrame.new(), Vector3.new(10, 10, 1))
		local function why(layer: any): string?
			return select(2, Surfaces.toScreen(layer, WHOLE))
		end
		expect(why(surface(world, nil, Enum.NormalId.Back))).toBe(
			"is in Sign, a SurfaceGui with no part (set its Adornee)"
		)
		expect(why(surface(world, sign, Enum.NormalId.Front))).toBe(
			"is on the Front face of Workspace.Board, turned away from the camera"
		)
		local far = part(world, "Far", CFrame.new(1000, 0, 0), Vector3.new(10, 10, 1))
		expect(why(surface(world, far, Enum.NormalId.Back))).toBe("is off screen")
		local wall = part(world, "Wall", CFrame.new(0, 0, 10), Vector3.new(20, 20, 1))
		block(wall)
		expect(why(surface(world, sign, Enum.NormalId.Back))).toBe("is behind Workspace.Wall")
		block(nil)
		world.game.Workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 20), Vector3.new(0, 0, 40))
		expect(why(surface(world, sign, Enum.NormalId.Back))).toBe("is behind the camera")
	end)

	test("the player's own character does not block their view of a sign", function()
		local world, Surfaces = scene()
		local sign = part(world, "Board", CFrame.new(), Vector3.new(10, 10, 1))
		local character = world.Instance.new("Model")
		character.Name = "Player"
		character.Parent = world.game.Workspace
		local body = part(world, "Torso", CFrame.new(0, 0, 10), Vector3.new(4, 4, 1))
		body.Parent = character
		world:set(world.player, "Character", character)
		world:stub("Workspace", "Raycast", function(_: any, _origin: any, _direction: any, params: any): any
			for _, ignored in params.FilterDescendantsInstances do
				if body == ignored or body:IsDescendantOf(ignored) then
					return nil
				end
			end
			return { Instance = body }
		end)
		expect(select(2, Surfaces.toScreen(surface(world, sign, Enum.NormalId.Back), WHOLE))).toBeNil()
	end)

	test("every face has its own axes, so a canvas reads the right way round on each", function()
		local world, Surfaces = scene()
		local camera = world.game.Workspace.CurrentCamera
		local sign = part(world, "Box", CFrame.new(), Vector3.new(4, 4, 4))
		for face, from in
			{
				[Enum.NormalId.Back] = Vector3.new(0, 0, 20),
				[Enum.NormalId.Front] = Vector3.new(0, 0, -20),
				[Enum.NormalId.Right] = Vector3.new(20, 0, 0),
				[Enum.NormalId.Left] = Vector3.new(-20, 0, 0),
				[Enum.NormalId.Top] = Vector3.new(0, 20, 0),
				[Enum.NormalId.Bottom] = Vector3.new(0, -20, 0),
			} :: { [any]: Vector3 }
		do
			camera.CFrame = CFrame.lookAt(from, Vector3.zero, if from.Y ~= 0 then Vector3.zAxis else Vector3.yAxis)
			local rect = Surfaces.toScreen(surface(world, sign, face), WHOLE)
			expect(rect).never.toBeNil()
		end
	end)

	test("a BillboardGui shows around its part, attachment or model, its size in pixels and studs", function()
		local world, Surfaces, block = scene()
		local post = part(world, "Post", CFrame.new(0, 0, 0), Vector3.one)
		local board = world.Instance.new("BillboardGui")
		board.Name = "Tag"
		board.Size = UDim2.fromOffset(100, 50)
		board.MaxDistance = 100
		board.Adornee = post
		world:set(board, "AbsoluteSize", Vector2.new(100, 50))
		board.Parent = world.player.PlayerGui
		close(
			Surfaces.toScreen(board, { min = Vector2.zero, max = Vector2.new(100, 50) }),
			CENTRE - Vector2.new(50, 25),
			CENTRE + Vector2.new(50, 25)
		)
		board.Size = UDim2.fromScale(1, 1) -- a stud each way: 25 pixels at 20 studs
		close(
			Surfaces.toScreen(board, { min = Vector2.zero, max = Vector2.new(100, 50) }),
			CENTRE - Vector2.new(12.5, 12.5),
			CENTRE + Vector2.new(12.5, 12.5)
		)

		local attachment = world.Instance.new("Attachment", post)
		world:set(attachment, "WorldPosition", Vector3.new(0, 0, 0))
		board.Adornee = attachment
		expect(Surfaces.toScreen(board, WHOLE)).never.toBeNil()
		local model = world.Instance.new("Model", world.game.Workspace)
		world:stub(model, "GetPivot", function()
			return CFrame.new()
		end)
		board.Adornee = model
		expect(Surfaces.toScreen(board, WHOLE)).never.toBeNil()

		local wall = part(world, "Wall", CFrame.new(0, 0, 10), Vector3.new(20, 20, 1))
		block(wall)
		expect(select(2, Surfaces.toScreen(board, WHOLE))).toBe("is behind Workspace.Wall")
		board.AlwaysOnTop = true
		expect(Surfaces.toScreen(board, WHOLE)).never.toBeNil()
	end)

	test("a BillboardGui a player cannot see says why", function()
		local world, Surfaces = scene()
		local post = part(world, "Post", CFrame.new(0, 0, 0), Vector3.one)
		local board = world.Instance.new("BillboardGui")
		board.Name = "Tag"
		board.Size = UDim2.fromOffset(100, 50)
		board.MaxDistance = 10
		world:set(board, "AbsoluteSize", Vector2.new(100, 50))
		board.Parent = world.player.PlayerGui
		local function why(): string?
			return select(2, Surfaces.toScreen(board, WHOLE))
		end
		expect(why()).toBe("is in Tag, a BillboardGui with nothing to show on (set its Adornee)")
		board.Adornee = post
		expect(why()).toBe("is farther than Tag's MaxDistance (10 studs)")
		board.MaxDistance = math.huge
		board.StudsOffsetWorldSpace = Vector3.new(500, 0, 0)
		expect(why()).toBe("is off screen")
		board.StudsOffsetWorldSpace = Vector3.zero
		world:set(board, "AbsoluteSize", Vector2.zero)
		expect(why()).toBe("is in Tag, which has no size")
		expect(select(2, Surfaces.toScreen(world.Instance.new("ScreenGui"), WHOLE))).toBe("is inside a ScreenGui")
	end)

	test("an element on a SurfaceGui is visible where the camera shows it, within the screen", function()
		local world, _, block = scene()
		local Query = world:require(`{session.RUNTIME}/Client/Query/Query.luau`)
		local sign = part(world, "Board", CFrame.new(), Vector3.new(10, 10, 1))
		local layer = surface(world, sign, Enum.NormalId.Back)
		local label = session.builder(world)("TextLabel", { Text = "Open", AbsoluteSize = Vector2.new(100, 100) })
		label.Parent = layer
		local rect = Query.visibility(label)
		expect(rect).never.toBeNil()
		block(sign.Parent)
		expect(select(2, Query.visibility(label))).toBe("is behind Workspace")
	end)
end)
