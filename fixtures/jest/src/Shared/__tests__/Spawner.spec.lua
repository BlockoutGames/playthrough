-- A spec for a module that uses Roblox's datatypes and Instance.new: Lune's own stand-ins run it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

local Spawner = require(script.Parent.Parent.Spawner)

describe("Spawner", function()
	afterEach(function()
		local built = workspace:FindFirstChild("Pads")
		if built then
			built:Destroy()
		end
	end)

	it("finds the point ahead with Vector3 and CFrame math", function()
		local origin = CFrame.new(10, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
		local ahead = Spawner.ahead(origin, 5)
		expect(typeof(ahead)).toBe("Vector3")
		expect((ahead - Vector3.new(5, 0, 0)).Magnitude).toBeLessThan(1e-4)
		expect((Vector3.new(1, 2, 3) + Vector3.new(1, 1, 1)) * 2).toEqual(Vector3.new(4, 6, 8))
	end)

	it("faces a target as Roblox's CFrame.lookAt does", function()
		local look = Spawner.facing(Vector3.zero, Vector3.new(0, 0, -10)).LookVector
		expect((look - Vector3.new(0, 0, -1)).Magnitude).toBeLessThan(1e-4)
		local turned = Spawner.facing(Vector3.zero, Vector3.new(1, 0, -1))
		expect(turned.LookVector:Dot(Vector3.new(1, 0, -1).Unit)).toBeCloseTo(1, 4)
		expect(turned.RightVector:Dot(Vector3.new(1, 0, 1).Unit)).toBeCloseTo(1, 4)
	end)

	it("builds an instance tree with attributes in the Workspace", function()
		local model = Spawner.build("Pads", CFrame.new(0, 5, 0), 3)
		expect(model.Parent).toBe(workspace)
		expect(model:GetAttribute("Count")).toBe(3)
		expect(#model:GetChildren()).toBe(3)
		local pad = model:FindFirstChild("Pad2")
		expect(pad:IsA("BasePart")).toBe(true)
		expect(pad:GetAttribute("Index")).toBe(2)
		expect(pad.CFrame.Position).toEqual(Vector3.new(8, 5, 0))
		expect(pad.Color).toEqual(Color3.fromRGB(0, 170, 255))
		expect(model:Clone():FindFirstChild("Pad3"):GetAttribute("Index")).toBe(3)
		expect(workspace:WaitForChild("Pads")).toBe(model)
		expect(UDim2.fromScale(1, 0.5).Y.Scale).toBe(0.5)
		expect(Enum.Material.Plastic.Name).toBe("Plastic")
	end)
end)
