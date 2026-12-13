--!strict
-- One test in a spec card: a run button, its mark, its name (a click opens it in the editor) and
-- its time, and under it the failure when it failed.

local Button = require("./Button")
local Create = require("../Create")
local Failure = require("./Failure")
local Format = require("../../Model/Format")
local Results = require("../../Model/Results")
local Theme = require("../Theme")
local Types = require("../../Model/Types")

local TestRow = {}

export type Actions = Failure.Actions & { run: () -> () }
export type Row = {
	frame: Frame,
	run: TextButton,
	setState: (state: string) -> (),
	showTest: (file: string, test: Types.Test) -> (),
}

function TestRow.new(name: string, line: number?, order: number, actions: Actions): Row
	local row = Theme.size.row
	local run = Button.new("▶", 22, actions.run)
	local mark = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(16, row),
		Position = UDim2.fromOffset(26, 0),
		Font = Theme.font.bold,
		TextSize = Theme.textSize.body,
	})
	local title = Create.new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -96, 0, row),
		Position = UDim2.fromOffset(44, 0),
		Font = Theme.font.body,
		TextSize = Theme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = name,
		AutoButtonColor = false,
	})
	Theme.paint(title, "TextColor3", "text")
	title.Activated:Connect(function()
		actions.openSpec(line)
	end)
	local time = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(48, row),
		Position = UDim2.new(1, -48, 0, 0),
		Font = Theme.font.body,
		TextSize = Theme.textSize.small,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	Theme.paint(time, "TextColor3", "muted")
	local details = Create.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -44, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Visible = false,
	}, { Create.list(2), Create.new("UIPadding", { PaddingLeft = UDim.new(0, 44) }) })
	local frame = Create.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, { Create.list(2), Create.line(row, 0, { run, mark, title, time }), details })

	local function setState(state: string)
		local text: string, tone: Types.Tone = Format.mark(state)
		mark.Text = text
		Theme.paint(mark, "TextColor3", tone)
	end
	setState("pending")

	return {
		frame = frame,
		run = run,
		setState = setState,
		-- A test's result: its mark, its time, and its failure or none.
		showTest = function(file: string, test: Types.Test)
			setState(Results.state(test))
			time.Text = if test.status == "skipped" then "" else Format.seconds(test.seconds)
			for _, child in details:GetChildren() do
				if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
					child:Destroy()
				end
			end
			details.Visible = test.status == "failed"
			if test.status == "failed" then
				Failure.fill(details, file, test, actions)
			end
		end,
	}
end

return TestRow
