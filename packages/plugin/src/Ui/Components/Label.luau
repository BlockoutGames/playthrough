--!strict
-- Wrapping text that fills its stack's width.

local Create = require("../Create")
local Theme = require("../Theme")

local Label = {}

function Label.new(text: string, role: Theme.Role, order: number, size: number?): TextLabel
	local label = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Theme.font.body,
		TextSize = size or Theme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = text,
		LayoutOrder = order,
	})
	Theme.paint(label, "TextColor3", role)
	return label
end

-- Shows new text in a tone.
function Label.set(label: TextLabel, text: string, role: Theme.Role)
	label.Text = text
	Theme.paint(label, "TextColor3", role)
end

return Label
