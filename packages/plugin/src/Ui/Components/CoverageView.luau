--!strict
-- The Coverage page: the last run's coverage per script, worst first, as serve sends it. A click
-- on a script opens it at its first missed line.

local Create = require("../Create")
local Format = require("../../Model/Format")
local Label = require("./Label")
local LinkButton = require("./LinkButton")
local Page = require("./Page")
local Theme = require("../Theme")
local Types = require("../../Model/Types")

local CoverageView = {}

export type Actions = { refresh: () -> (), open: (entry: Types.CoverageFile) -> () }

local function row(entry: Types.CoverageFile, order: number, onClick: () -> ()): TextButton
	local percent = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(56, Theme.size.row),
		Font = Theme.font.strong,
		TextSize = Theme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = string.format("%.1f%%", entry.percent),
	})
	Theme.paint(percent, "TextColor3", Format.coverageTone(entry.percent))
	local file = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -64, 0, Theme.size.row),
		Position = UDim2.fromOffset(64, 0),
		Font = Theme.font.body,
		TextSize = Theme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = `{entry.file}  ({entry.covered}/{entry.total})`,
	})
	-- A script with no instance in the place can only open in the editor.
	Theme.paint(file, "TextColor3", if entry.instance then "text" else "muted")
	local button = Create.new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.size.row),
		Text = "",
		LayoutOrder = order,
	}, { percent, file })
	button.Activated:Connect(onClick)
	return button
end

-- Returns the function that shows a coverage on `page`.
function CoverageView.new(page: ScrollingFrame, actions: Actions): (coverage: Types.Coverage) -> ()
	return function(coverage: Types.Coverage)
		Page.clear(page)
		local size = if #coverage.files == 0 then Theme.textSize.body else Theme.textSize.small
		Label.new(Format.coverageHeading(coverage), "muted", 0, size).Parent = page
		LinkButton.new("Refresh", 1, actions.refresh).Parent = page
		for order, entry in coverage.files do
			row(entry, order + 1, function()
				actions.open(entry)
			end).Parent = page
		end
	end
end

return CoverageView
