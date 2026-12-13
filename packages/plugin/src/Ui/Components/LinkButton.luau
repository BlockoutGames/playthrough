--!strict
-- A text button that reads as a link, sized to its text.

local Create = require("../Create")
local Theme = require("../Theme")

local LinkButton = {}

function LinkButton.new(text: string, order: number, onClick: () -> ()): TextButton
	local link = Create.new("TextButton", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 18),
		Font = Theme.font.body,
		TextSize = Theme.textSize.small,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		LayoutOrder = order,
	})
	Theme.paint(link, "TextColor3", "accent")
	link.Activated:Connect(onClick)
	return link
end

return LinkButton
