--!strict
-- A push button in the theme's colours. A toggle shows "on" in the accent colour; a button that
-- can't be used during a run is dimmed.

local Create = require("../Create")
local Theme = require("../Theme")

local Button = {}

function Button.new(text: string, width: number, onClick: () -> ()): TextButton
	local button = Create.new("TextButton", {
		Size = UDim2.fromOffset(width, Theme.size.control),
		BorderSizePixel = 0,
		Font = Theme.font.strong,
		TextSize = Theme.textSize.body,
		Text = text,
		AutoButtonColor = true,
	}, { Create.new("UICorner", { CornerRadius = UDim.new(0, 4) }) })
	Theme.paint(button, "BackgroundColor3", "button")
	Theme.paint(button, "TextColor3", "text")
	button.Activated:Connect(onClick)
	return button
end

function Button.setOn(button: TextButton, on: boolean)
	Theme.paint(button, "BackgroundColor3", if on then "accent" else "button")
end

function Button.setDimmed(button: TextButton, dimmed: boolean)
	button.AutoButtonColor = not dimmed
	button.TextTransparency = if dimmed then 0.5 else 0
end

return Button
