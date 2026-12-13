--!strict
-- Instance.new with its properties and children in one call, and the layouts the panel repeats.

local Create = {}

function Create.new(className: string, properties: { [string]: any }, children: { any }?): any
	local instance = Instance.new(className :: any)
	for key, value in properties do
		(instance :: any)[key] = value
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	return instance
end

-- A vertical stack in LayoutOrder.
function Create.list(padding: number): any
	return Create.new("UIListLayout", { Padding = UDim.new(0, padding), SortOrder = Enum.SortOrder.LayoutOrder })
end

-- A transparent frame of fixed height that holds a line of controls placed by Position.
function Create.line(height: number, order: number, children: { any }): Frame
	return Create.new(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order },
		children
	)
end

return Create
