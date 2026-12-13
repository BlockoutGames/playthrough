--!strict
-- A scrolling page that stacks its children and grows its canvas to fit them.

local Create = require("../Create")
local Theme = require("../Theme")

local Page = {}

function Page.new(name: string): ScrollingFrame
	return Create.new("ScrollingFrame", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
	}, { Create.list(Theme.size.gap) })
end

-- Removes what a page shows, keeping its layout.
function Page.clear(page: Instance)
	for _, child in page:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

return Page
