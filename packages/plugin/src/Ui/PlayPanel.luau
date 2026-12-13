--!strict
-- The Playthrough Recorder window in a play session's client: Record, Pick, Check text and Clear,
-- the status line, and two tabs: the recording as a spec file, and the picked element's locators.

local Button = require("./Components/Button")
local CodeBox = require("./Components/CodeBox")
local Create = require("./Create")
local Label = require("./Components/Label")
local Page = require("./Components/Page")
local Picker = require("../Model/Picker")
local PickerView = require("./Components/PickerView")
local Tabs = require("./Components/Tabs")
local Theme = require("./Theme")
local Types = require("../Model/Types")

local PlayPanel = {}

export type Actions = { toggleRecording: () -> (), pick: () -> (), checkText: () -> (), clear: () -> () }

export type PlayPanel = {
	setStatus: (text: string, tone: Types.Tone?) -> (),
	setRecording: (recording: boolean) -> (),
	setCode: (source: string) -> (),
	showPick: (candidates: { Picker.Candidate }?, problem: string?) -> (),
	root: Frame,
}

function PlayPanel.new(parent: Instance, actions: Actions): PlayPanel
	local codePage = Page.new("Recording")
	local pickerPage = Page.new("Picker")
	pickerPage.Visible = false

	local record = Button.new("Record", 70, actions.toggleRecording)
	local pick = Button.new("Pick", 50, actions.pick)
	pick.Position = UDim2.fromOffset(74, 0)
	local check = Button.new("Check text", 84, actions.checkText)
	check.Position = UDim2.fromOffset(128, 0)
	local clear = Button.new("Clear", 54, actions.clear)
	clear.Position = UDim2.fromOffset(216, 0)
	local status =
		Label.new("Press Record, then play: clicks, typing, prompts and parts clicked become a spec.", "muted", 2)
	local tabs = Tabs.new(3, {
		{ id = "recording", label = "Recording", width = 80 },
		{ id = "picker", label = "Picker", width = 60 },
	}, function(tab)
		codePage.Visible = tab == "recording"
		pickerPage.Visible = tab == "picker"
	end)

	Label.new(CodeBox.HINT, "muted", 0, Theme.textSize.small).Parent = codePage
	local code = CodeBox.new("", 1)
	code.Parent = codePage
	local showPick = PickerView.new(
		pickerPage,
		"Press Pick, then click an element in the game, or select one under PlayerGui in the Explorer."
	)

	local margin = Theme.size.margin
	local top = Create.new("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -2 * margin, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(margin, margin),
	}, {
		Create.list(Theme.size.gap),
		Create.line(Theme.size.control, 1, { record, pick, check, clear }),
		status,
		tabs,
	})
	local root = Create.new("Frame", {
		Name = "PlaythroughRecorder",
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, { top, codePage, pickerPage })
	Theme.paint(root, "BackgroundColor3", "background")
	root.Parent = parent

	local function layout()
		local height = top.AbsoluteSize.Y + 2 * margin
		for _, page in { codePage, pickerPage } do
			page.Position = UDim2.fromOffset(margin, height)
			page.Size = UDim2.new(1, -2 * margin, 1, -height - margin)
		end
	end
	top:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	return {
		setStatus = function(text: string, tone: Types.Tone?)
			Label.set(status, text, tone or "muted")
		end,
		setRecording = function(recording: boolean)
			record.Text = if recording then "Stop" else "Record"
			Button.setOn(record, recording)
		end,
		setCode = function(source: string)
			code.Text = source
		end,
		showPick = function(candidates: { Picker.Candidate }?, problem: string?)
			showPick(candidates, problem)
		end,
		root = root,
	}
end

return PlayPanel
