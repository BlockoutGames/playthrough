--!strict
-- The run controls: Run all, Rerun failed, Watch, Trace and Report, wrapping when the panel is narrow.

local Button = require("./Button")
local Create = require("../Create")
local Theme = require("../Theme")

local Toolbar = {}

export type Actions = {
	runAll: () -> (),
	runFailed: () -> (),
	toggleWatch: () -> (),
	toggleTrace: () -> (),
	showReport: () -> (),
}
export type Toolbar = {
	frame: Frame,
	setRunning: (running: boolean) -> (),
	setToggles: (watching: boolean, tracing: boolean) -> (),
}

function Toolbar.new(order: number, actions: Actions): Toolbar
	local runAll = Button.new("Run all", 64, actions.runAll)
	local rerun = Button.new("Rerun failed", 92, actions.runFailed)
	local watch = Button.new("Watch", 60, actions.toggleWatch)
	local trace = Button.new("Trace", 52, actions.toggleTrace)
	local report = Button.new("Report", 60, actions.showReport)
	local buttons = { runAll, rerun, watch, trace, report }
	for index, button in buttons do
		button.LayoutOrder = index
	end
	local frame = Create.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.size.control),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, {
		Create.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Wraps = true,
		}),
		table.unpack(buttons),
	})

	return {
		frame = frame,
		setRunning = function(running: boolean)
			Button.setDimmed(runAll, running)
			Button.setDimmed(rerun, running)
		end,
		setToggles = function(watching: boolean, tracing: boolean)
			Button.setOn(watch, watching)
			watch.Text = if watching then "Watching" else "Watch"
			watch.Size = UDim2.fromOffset(if watching then 76 else 60, Theme.size.control)
			Button.setOn(trace, tracing)
		end,
	}
end

return Toolbar
