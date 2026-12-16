--!strict
-- The stage's spatial queries (packages/backstage/src/builtins/WorldRoot.luau) where they go beyond
-- the contract Studio also runs: each shape against each, the filters, and collision groups.
local Mock = require("../../packages/runtime/src/Shared/Doubles/Mock")
local Playthrough = require("../../packages/runtime/src")
local Stage = require("../../packages/cli/src/unit/stage")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

return Playthrough.spec(function()
	local function world(): (any, any)
		local stage = Stage.new({ runtime = "packages/runtime/src" }, nil, Mock)
		return stage, stage.game:GetService("Workspace")
	end
	local function part(stage: any, at: Vector3, size: Vector3, fields: { [string]: any }?): any
		local made = stage.Instance.new("Part")
		made.Anchored = true
		made.Size = size
		made.CFrame = CFrame.new(at)
		for key, value in (fields or {}) :: { [string]: any } do
			made[key] = value
		end
		made.Parent = stage.game:GetService("Workspace")
		return made
	end
	local function near(a: Vector3, b: Vector3)
		expect((a - b).Magnitude).toBeLessThan(1e-3)
	end

	describe("casts", function()
		test("a ray hits the nearest face it enters, with its point, normal, distance and material", function()
			local stage, workspace = world()
			local floor =
				part(stage, Vector3.new(0, -0.5, 0), Vector3.new(20, 1, 20), { Material = Enum.Material.Grass })
			part(stage, Vector3.new(0, -5, 0), Vector3.new(20, 1, 20))
			local hit = workspace:Raycast(Vector3.new(1, 10, 2), Vector3.new(0, -20, 0))
			expect(typeof(hit)).toBe("RaycastResult")
			expect(hit.Instance).toBe(floor)
			near(hit.Position, Vector3.new(1, 0, 2))
			near(hit.Normal, Vector3.yAxis)
			expect(hit.Distance).toBeCloseTo(10)
			expect(hit.Material).toBe(Enum.Material.Grass)
			-- Too short, pointing away, or starting inside: no hit.
			expect(workspace:Raycast(Vector3.new(1, 10, 2), Vector3.new(0, -5, 0))).toBeNil()
			expect(workspace:Raycast(Vector3.new(1, 10, 2), Vector3.new(0, 5, 0))).toBeNil()
			expect(workspace:Raycast(Vector3.new(0, -0.5, 0), Vector3.new(0, -3, 0))).toBeNil()
			expect(workspace:Raycast(Vector3.new(30, 10, 0), Vector3.new(0, -20, 0))).toBeNil()
			expect(workspace:Raycast(Vector3.new(-20, 1, 0), Vector3.new(10, 10, 0))).toBeNil()
		end)

		test("a ray meets a turned box on its face and a ball on its sphere", function()
			local stage, workspace = world()
			local wall = part(stage, Vector3.zero, Vector3.new(2, 10, 10))
			wall.CFrame = CFrame.Angles(0, math.rad(45), 0)
			local hit = workspace:Raycast(Vector3.new(-10, 0, 0), Vector3.new(20, 0, 0))
			expect(hit.Position.X).toBeCloseTo(-math.sqrt(2), 3)
			near(hit.Normal, Vector3.new(-1, 0, 1).Unit)
			wall:Destroy()
			local ball = part(stage, Vector3.new(0, 0, 0), Vector3.new(4, 4, 4), { Shape = Enum.PartType.Ball })
			local round = workspace:Raycast(Vector3.new(-10, 1, 0), Vector3.new(20, 0, 0))
			expect(round.Instance).toBe(ball)
			near(round.Position, Vector3.new(-math.sqrt(3), 1, 0))
			near(round.Normal, Vector3.new(-math.sqrt(3), 1, 0) / 2)
			expect(workspace:Raycast(Vector3.new(-10, 3, 0), Vector3.new(20, 0, 0))).toBeNil()
			expect(workspace:Raycast(Vector3.zero, Vector3.new(20, 0, 0))).toBeNil()
		end)

		test("a block cast stops where it first touches, and skips a part it starts inside", function()
			local stage, workspace = world()
			local floor = part(stage, Vector3.new(0, -0.5, 0), Vector3.new(20, 1, 20))
			part(stage, Vector3.new(0, 10, 0), Vector3.new(6, 6, 6), { CanCollide = false }) -- around the cast
			local hit = workspace:Blockcast(CFrame.new(0, 10, 0), Vector3.new(2, 2, 2), Vector3.new(0, -20, 0))
			expect(hit.Instance).toBe(floor)
			expect(hit.Distance).toBeCloseTo(9)
			near(hit.Normal, Vector3.yAxis)
			near(hit.Position, Vector3.new(0, 0, 0))
			-- A turned box reaches lower: its corner touches first.
			local turned = workspace:Blockcast(
				CFrame.Angles(0, 0, math.rad(45)) + Vector3.new(0, 10, 0),
				Vector3.new(2, 2, 2),
				Vector3.new(0, -20, 0)
			)
			expect(turned.Distance).toBeCloseTo(10 - math.sqrt(2), 3)
		end)

		test("a block cast meets a ball, and a sphere cast meets a box and a ball", function()
			local stage, workspace = world()
			local ball = part(stage, Vector3.zero, Vector3.new(2, 2, 2), { Shape = Enum.PartType.Ball })
			local onBall = workspace:Blockcast(CFrame.new(0, 10, 0), Vector3.new(2, 2, 2), Vector3.new(0, -20, 0))
			expect(onBall.Instance).toBe(ball)
			expect(onBall.Distance).toBeCloseTo(8, 3)
			near(onBall.Normal, Vector3.yAxis)
			near(onBall.Position, Vector3.new(0, 1, 0))
			local sphere = workspace:Spherecast(Vector3.new(0, 10, 0), 1, Vector3.new(0, -20, 0))
			expect(sphere.Distance).toBeCloseTo(8)
			near(sphere.Position, Vector3.new(0, 1, 0))
			expect(workspace:Spherecast(Vector3.new(5, 10, 0), 1, Vector3.new(0, -20, 0))).toBeNil()
			expect(workspace:Spherecast(Vector3.new(0, 0.5, 0), 1, Vector3.new(0, -20, 0))).toBeNil()
			ball:Destroy()
			local box = part(stage, Vector3.new(0, -0.5, 0), Vector3.new(4, 1, 4))
			local onBox = workspace:Spherecast(Vector3.new(0, 10, 0), 1, Vector3.new(0, -20, 0))
			expect(onBox.Instance).toBe(box)
			expect(onBox.Distance).toBeCloseTo(9, 3)
			near(onBox.Normal, Vector3.yAxis)
			-- Past the edge, the ball meets the box's corner.
			local edge = workspace:Spherecast(Vector3.new(2.6, 10, 0), 1, Vector3.new(0, -20, 0))
			expect(edge.Distance).toBeCloseTo(10 - math.sqrt(1 - 0.6 ^ 2), 3)
			expect(workspace:Spherecast(Vector3.new(0, 0, 0), 1, Vector3.new(0, -20, 0))).toBeNil()
			expect(workspace:Spherecast(Vector3.new(0, 10, 0), 1, Vector3.new(0, -5, 0))).toBeNil()
			expect(workspace:Blockcast(CFrame.new(5, 10, 0), Vector3.new(2, 2, 2), Vector3.new(0, -20, 0))).toBeNil()
			box:Destroy()
			part(stage, Vector3.zero, Vector3.new(2, 2, 2), { Shape = Enum.PartType.Ball })
			expect(workspace:Blockcast(CFrame.new(0, 0, 0), Vector3.new(2, 2, 2), Vector3.new(0, -20, 0))).toBeNil()
		end)
	end)

	describe("filters", function()
		test("Exclude and Include by descendants, RespectCanCollide, and CanQuery off", function()
			local stage, workspace = world()
			local model = stage.Instance.new("Model", workspace)
			local top = part(stage, Vector3.new(0, 5, 0), Vector3.new(4, 1, 4))
			top.Parent = model
			local ghost = part(stage, Vector3.new(0, 3, 0), Vector3.new(4, 1, 4), { CanCollide = false })
			part(stage, Vector3.new(0, 2, 0), Vector3.new(4, 1, 4), { CanCollide = false, CanQuery = false })
			local floor = part(stage, Vector3.new(0, 0, 0), Vector3.new(4, 1, 4))
			local down = Vector3.new(0, -20, 0)
			local from = Vector3.new(0, 10, 0)
			expect(workspace:Raycast(from, down).Instance).toBe(top)
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { model }
			expect(workspace:Raycast(from, down, params).Instance).toBe(ghost)
			params.RespectCanCollide = true
			expect(workspace:Raycast(from, down, params).Instance).toBe(floor)
			params.FilterType = Enum.RaycastFilterType.Include
			params.RespectCanCollide = false
			expect(workspace:Raycast(from, down, params).Instance).toBe(top)
		end)

		test("overlap queries: bounds in a box and a radius, parts in a part, MaxParts", function()
			local stage, workspace = world()
			local a = part(stage, Vector3.new(0, 0, 0), Vector3.new(2, 2, 2))
			local b = part(stage, Vector3.new(3, 0, 0), Vector3.new(2, 2, 2))
			local ball = part(stage, Vector3.new(0, 3, 0), Vector3.new(2, 2, 2), { Shape = Enum.PartType.Ball })
			expect(workspace:GetPartBoundsInBox(CFrame.new(1.5, 0, 0), Vector3.new(0.8, 1, 1))).toEqual({})
			expect(workspace:GetPartBoundsInBox(CFrame.new(1.5, 0, 0), Vector3.new(2, 1, 1))).toEqual({ a, b })
			expect(workspace:GetPartBoundsInRadius(Vector3.new(0, 1.5, 0), 0.6)).toEqual({ a, ball })
			local one = OverlapParams.new()
			one.MaxParts = 1
			expect(workspace:GetPartBoundsInRadius(Vector3.new(0, 1.5, 0), 0.6, one)).toEqual({ a })
			-- A turned part's bounds are wider than the part.
			b.CFrame = CFrame.new(3, 0, 0) * CFrame.Angles(0, math.rad(45), 0)
			expect(workspace:GetPartBoundsInRadius(Vector3.new(4.5, 0, 1.3), 0.1)).toEqual({ b })
			expect(workspace:GetPartsInPart(b)).toEqual({})
			local probe = stage.Instance.new("Part")
			probe.Size = Vector3.new(1, 1, 1)
			probe.CFrame = CFrame.new(0, 2.8, 0)
			expect(workspace:GetPartsInPart(probe)).toEqual({ ball })
			probe.Shape = Enum.PartType.Ball
			probe.CFrame = CFrame.new(-1.3, 1.3, 0)
			expect(workspace:GetPartsInPart(probe)).toEqual({ a })
			probe.CFrame = CFrame.new(0, 4.4, 0)
			expect(workspace:GetPartsInPart(probe)).toEqual({ ball })
		end)
	end)

	describe("physics", function()
		test("moves a part with no change events, where stage:set fires them", function()
			local stage, workspace = world()
			local body = part(stage, Vector3.new(0, 10, 0), Vector3.new(2, 2, 2), { Anchored = false })
			local fired = {}
			for _, name in { "CFrame", "Position", "AssemblyLinearVelocity" } do
				body:GetPropertyChangedSignal(name):Connect(function()
					table.insert(fired, name)
				end)
			end
			body.Changed:Connect(function(name: string)
				table.insert(fired, `Changed {name}`)
			end)
			stage:physics(body, { CFrame = CFrame.new(0, 20, 0), AssemblyLinearVelocity = Vector3.new(0, -5, 0) })
			stage:physics(body, { Position = Vector3.new(1, 20, 0) })
			expect(fired).toEqual({})
			near(body.Position, Vector3.new(1, 20, 0))
			near(body.AssemblyLinearVelocity, Vector3.new(0, -5, 0))
			stage:set(body, "CFrame", CFrame.new(0, 30, 0))
			expect(fired).toEqual({ "Changed CFrame", "CFrame" })
			expect(function()
				stage:physics(body, { Size = Vector3.one })
			end).toThrow("physics does not move Size")
			expect(function()
				stage:physics(workspace, { CFrame = CFrame.identity })
			end).toThrow("moves a BasePart, not a Workspace")
			expect(workspace:Raycast(Vector3.new(0, 40, 0), Vector3.new(0, -20, 0)).Instance).toBe(body)
		end)

		test("fires Touched and TouchEnded on both parts as contact starts and ends", function()
			local stage = world()
			local floor = part(stage, Vector3.new(0, -0.5, 0), Vector3.new(20, 1, 20))
			local wall = part(stage, Vector3.new(5, 0, 0), Vector3.new(1, 10, 1), { CanTouch = false })
			local body = part(stage, Vector3.new(0, 10, 0), Vector3.new(2, 2, 2), { Anchored = false })
			local events = {}
			for _, item in { floor, body } do
				for _, event in { "Touched", "TouchEnded" } do
					item[event]:Connect(function(other: any)
						table.insert(events, `{item.Name}.{event}({other.Name})`)
					end)
				end
			end
			floor.Name, body.Name = "Floor", "Body"
			stage:physics(body, { CFrame = CFrame.new(0, 1, 0) })
			stage:physics(body, { CFrame = CFrame.new(1, 1, 0) }) -- still touching: nothing new
			stage:physics(body, { CFrame = CFrame.new(5, 3, 0) }) -- into the wall, which cannot be touched
			expect(events).toEqual({
				"Body.Touched(Floor)",
				"Floor.Touched(Body)",
				"Body.TouchEnded(Floor)",
				"Floor.TouchEnded(Body)",
			})
			-- Anchored parts do not touch each other, and a part out of Workspace touches nothing.
			body.Anchored = true
			stage:physics(body, { CFrame = CFrame.new(0, 1, 0) })
			body.Anchored = false
			body.Parent = nil
			stage:physics(body, { CFrame = CFrame.new(0, 1, 0) })
			expect(#events).toBe(4)
			expect(wall.CanTouch).toBe(false)
		end)
	end)

	describe("collision groups", function()
		test("are registered on Workspace and PhysicsService alike, and filter a query", function()
			local stage, workspace = world()
			local physics = stage.game:GetService("PhysicsService")
			workspace:RegisterCollisionGroup("Players")
			physics:RegisterCollisionGroup("Players")
			physics:RegisterCollisionGroup("Effects")
			expect(physics:IsCollisionGroupRegistered("Players")).toBe(true)
			expect(workspace:GetMaxCollisionGroups()).toBe(32)
			workspace:CollisionGroupSetCollidable("Players", "Effects", false)
			expect(physics:CollisionGroupsAreCollidable("Effects", "Players")).toBe(false)
			expect(physics:GetRegisteredCollisionGroups()).toEqual({
				{ id = 0, mask = 7, name = "Default" },
				{ id = 1, mask = 3, name = "Players" },
				{ id = 2, mask = 5, name = "Effects" },
			})
			local effect = part(stage, Vector3.new(0, 5, 0), Vector3.new(4, 1, 4), { CollisionGroup = "Effects" })
			local floor = part(stage, Vector3.zero, Vector3.new(4, 1, 4))
			local params = RaycastParams.new()
			params.CollisionGroup = "Players"
			expect(workspace:Raycast(Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), params).Instance).toBe(floor)
			expect(workspace:Raycast(Vector3.new(0, 10, 0), Vector3.new(0, -20, 0)).Instance).toBe(effect)
			workspace:UnregisterCollisionGroup("Effects")
			expect(workspace:IsCollisionGroupRegistered("Effects")).toBe(false)
			expect(workspace:CollisionGroupsAreCollidable("Players", "Default")).toBe(true)
			expect(function()
				workspace:CollisionGroupsAreCollidable("Players", "Effects")
			end).toThrow('Collision group "Effects" is not registered')
			expect(function()
				workspace:UnregisterCollisionGroup("Default")
			end).toThrow("cannot be unregistered")
			for index = 1, 30 do
				workspace:RegisterCollisionGroup(`Group{index}`)
			end
			expect(function()
				workspace:RegisterCollisionGroup("OneTooMany")
			end).toThrow("32 groups are registered")
		end)
	end)
end)
