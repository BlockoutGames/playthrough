--!strict
-- Code to copy. A plugin cannot write to the clipboard, so this is a read-only TextBox: a click
-- selects all of it, and Ctrl+C copies it.

local Create = require("../Create")
local Theme = require("../Theme")

local CodeBox = {}

CodeBox.HINT = "Plugins cannot copy for you: click the code to select it all, then press Ctrl+C."

function CodeBox.new(text: string, order: number): TextBox
	local box = Create.new("TextBox", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BorderSizePixel = 0,
		Font = Enum.Font.Code,
		TextSize = Theme.textSize.small,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		MultiLine = true,
		ClearTextOnFocus = false,
		TextEditable = false,
		Text = text,
		LayoutOrder = order,
	}, {
		Create.new("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
		}),
		Create.new("UICorner", { CornerRadius = UDim.new(0, 4) }),
	})
	Theme.paint(box, "BackgroundColor3", "input")
	Theme.paint(box, "TextColor3", "text")
	box.Focused:Connect(function()
		box.SelectionStart = 1
		box.CursorPosition = #box.Text + 1
	end)
	return box
end

return CodeBox
