-- A module written for Roblox that builds instances: pads in a row in front of a spawn point,
-- parented to the Workspace, each with its index as an attribute.
local Spawner = {}

function Spawner.ahead(origin, studs)
	return origin:PointToWorldSpace(Vector3.new(0, 0, -studs))
end

function Spawner.build(name, origin, count)
	local model = Instance.new("Model")
	model.Name = name
	for index = 1, count do
		local pad = Instance.new("Part")
		pad.Name = "Pad" .. index
		pad.Size = Vector3.new(4, 1, 4)
		pad.CFrame = origin * CFrame.new(index * 4, 0, 0)
		pad.Color = Color3.fromRGB(0, 170, 255)
		pad:SetAttribute("Index", index)
		pad.Parent = model
	end
	model:SetAttribute("Count", count)
	model.Parent = workspace
	return model
end

function Spawner.facing(from, to)
	return CFrame.lookAt(from, to)
end

return Spawner
