--!strict
-- The Playthrough panel, a test explorer: the address bar, the run controls, the status line, and
-- the Tests, Coverage, Picker and Recorder tabs below them. It composes the components and passes
-- clicks to the app's handlers, holding back the run buttons while a run is going.

local AddressBar = require("./Components/AddressBar")
local Button = require("./Components/Button")
local CoverageView = require("./Components/CoverageView")
local Create = require("./Create")
local Label = require("./Components/Label")
local Locations = require("../Locations")
local Page = require("./Components/Page")
local Picker = require("../Model/Picker")
local PickerView = require("./Components/PickerView")
local RecorderView = require("./Components/RecorderView")
local SpecList = require("./Components/SpecList")
local Tabs = require("./Components/Tabs")
local Theme = require("./Theme")
local Toolbar = require("./Components/Toolbar")
local Types = require("../Model/Types")

local Panel = {}

export type Handlers = {
	connect: (address: string) -> (),
	runAll: () -> (),
	runFailed: () -> (),
	runSpec: (spec: Types.Spec) -> (),
	runTest: (spec: Types.Spec, name: string) -> (),
	toggleWatch: () -> (),
	toggleTrace: () -> (),
	showReport: () -> (),
	refreshCoverage: () -> (),
	openSpec: (file: string, line: number?) -> (),
	openScript: (location: Locations.Location) -> (),
	openCoverage: (entry: Types.CoverageFile) -> (),
	loadRecording: () -> (),
	saveRecording: () -> (),
	saveRecordingAsSpec: () -> (),
}

export type Panel = {
	setStatus: (text: string, tone: Types.Tone?) -> (),
	setSpecs: (specs: { Types.Spec }, listings: { [string]: Types.Listing }?) -> (),
	setRunning: (running: boolean) -> (),
	markRunning: (file: string, names: { string }?) -> (),
	showResult: (spec: Types.Spec, result: Types.Result) -> (),
	setToggles: (watching: boolean, tracing: boolean) -> (),
	setCoverage: (coverage: Types.Coverage) -> (),
	showPick: (candidates: { Picker.Candidate }?, problem: string?) -> (),
	setRecording: (source: string?) -> (),
	address: () -> string,
	root: Frame,
}

function Panel.new(parent: Instance, defaultAddress: string, handlers: Handlers): Panel
	local running = false
	-- A click that starts a run does nothing while one is going.
	local function idle<A...>(action: (A...) -> ()): (A...) -> ()
		return function(...: A...)
			if not running then
				action(...)
			end
		end
	end

	local testsPage = Page.new("Tests")
	local coveragePage = Page.new("Coverage")
	local pickerPage = Page.new("Picker")
	local recorderPage = Page.new("Recorder")
	local pages: { [string]: ScrollingFrame } =
		{ tests = testsPage, coverage = coveragePage, picker = pickerPage, recorder = recorderPage }
	for id, page in pages do
		page.Visible = id == "tests"
	end

	local addressBar = AddressBar.new(defaultAddress, 1, idle(handlers.connect))
	local toolbar = Toolbar.new(2, {
		runAll = idle(handlers.runAll),
		runFailed = idle(handlers.runFailed),
		toggleWatch = handlers.toggleWatch,
		toggleTrace = handlers.toggleTrace,
		showReport = handlers.showReport,
	})
	local status = Label.new("Start `playthrough serve` in your project, then Connect.", "muted", 3)
	local tabs = Tabs.new(4, {
		{ id = "tests", label = "Tests", width = 56 },
		{ id = "coverage", label = "Coverage", width = 74 },
		{ id = "picker", label = "Picker", width = 60 },
		{ id = "recorder", label = "Recorder", width = 74 },
	}, function(tab)
		for id, page in pages do
			page.Visible = id == tab
		end
		if tab == "coverage" then
			handlers.refreshCoverage()
		elseif tab == "recorder" then
			handlers.loadRecording()
		end
	end)
	local specList = SpecList.new(testsPage, {
		runSpec = idle(handlers.runSpec),
		runTest = idle(handlers.runTest),
		openSpec = handlers.openSpec,
		openScript = handlers.openScript,
	})
	local showCoverage = CoverageView.new(coveragePage, {
		refresh = handlers.refreshCoverage,
		open = handlers.openCoverage,
	})
	local showPick = PickerView.new(
		pickerPage,
		"Select a GUI element in the Explorer (under StarterGui, or PlayerGui while playing) for the "
			.. "locators that find it and nothing else, best first."
	)
	local setRecording = RecorderView.new(recorderPage, {
		load = function()
			handlers.loadRecording()
		end,
		save = function()
			handlers.saveRecording()
		end,
		saveSpec = function()
			handlers.saveRecordingAsSpec()
		end,
	})

	local margin = Theme.size.margin
	local top = Create.new("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -2 * margin, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(margin, margin),
	}, { Create.list(Theme.size.gap), addressBar.frame, toolbar.frame, status, tabs })
	local root = Create.new("Frame", {
		Name = "Playthrough",
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, { top, testsPage, coveragePage, pickerPage, recorderPage })
	Theme.paint(root, "BackgroundColor3", "background")
	root.Parent = parent

	-- The pages fill what the top leaves.
	local function layout()
		local height = top.AbsoluteSize.Y + 2 * margin
		for _, page in pages do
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
		setSpecs = specList.setSpecs,
		setRunning = function(value: boolean)
			running = value
			toolbar.setRunning(value)
			specList.setRunning(value)
			Button.setDimmed(addressBar.connect, value)
		end,
		markRunning = specList.markRunning,
		showResult = specList.showResult,
		setToggles = toolbar.setToggles,
		setCoverage = showCoverage,
		showPick = showPick,
		setRecording = setRecording,
		address = addressBar.address,
		root = root,
	}
end

return Panel
