--!strict
-- The Playthrough panel, a test explorer:
--   the address of `playthrough serve` and Connect;
--   Run all, Rerun failed, Watch (rerun on save), Trace and Report;
--   Tests: each spec file and each of its tests, with a run button for either, its result and
--   time, and under a failure its message with buttons that open the spec line in the editor or
--   the game script the error names in Studio;
--   Coverage: the last run's coverage per script, worst first; a click opens the script at its
--   first missed line.
-- Plain instances, coloured from Studio's theme.

local Connection = require("./Connection")
local Locations = require("./Locations")

local Panel = {}

export type Handlers = {
	connect: (address: string) -> (),
	runAll: () -> (),
	runFailed: () -> (),
	runSpec: (spec: Connection.Spec) -> (),
	runTest: (spec: Connection.Spec, name: string) -> (),
	toggleWatch: () -> (),
	toggleTrace: () -> (),
	showReport: () -> (),
	refreshCoverage: () -> (),
	openSpec: (file: string, line: number?) -> (),
	openScript: (location: Locations.Location) -> (),
	openCoverage: (entry: Connection.CoverageFile) -> (),
}

export type Listing = { tests: { { name: string, line: number? } }, error: string? }

export type Panel = {
	setStatus: (text: string, tone: Tone?) -> (),
	setSpecs: (specs: { Connection.Spec }, listings: { [string]: Listing }?) -> (),
	setRunning: (running: boolean) -> (),
	markRunning: (file: string, names: { string }?) -> (),
	showResult: (spec: Connection.Spec, result: any) -> (),
	setToggles: (watching: boolean, tracing: boolean) -> (),
	setCoverage: (coverage: Connection.Coverage) -> (),
	address: () -> string,
	root: Frame,
}

export type Tone = "normal" | "good" | "bad" | "muted"

local TONES: { [string]: Color3 } = {
	good = Color3.fromRGB(46, 160, 67),
	bad = Color3.fromRGB(218, 54, 51),
	flaky = Color3.fromRGB(210, 153, 34),
	skipped = Color3.fromRGB(140, 140, 140),
	accent = Color3.fromRGB(53, 132, 228),
}

local MARKS = { passed = "✓", failed = "✗", skipped = "–", pending = "○", running = "…" }

local function themeColor(name: string, fallback: Color3): Color3
	local ok, color = pcall(function()
		return (settings() :: any).Studio.Theme:GetColor((Enum.StudioStyleGuideColor :: any)[name])
	end)
	return if ok then color else fallback
end

local function colors()
	return {
		background = themeColor("MainBackground", Color3.fromRGB(46, 46, 46)),
		text = themeColor("MainText", Color3.fromRGB(230, 230, 230)),
		muted = themeColor("DimmedText", Color3.fromRGB(150, 150, 150)),
		button = themeColor("Button", Color3.fromRGB(60, 60, 60)),
		input = themeColor("InputFieldBackground", Color3.fromRGB(37, 37, 37)),
		border = themeColor("Border", Color3.fromRGB(34, 34, 34)),
		card = themeColor("Item", Color3.fromRGB(53, 53, 53)),
	}
end

local function make(className: string, properties: { [string]: any }, children: { any }?): any
	local instance = Instance.new(className :: any)
	for key, value in properties do
		(instance :: any)[key] = value
	end
	local list: { any } = children or {}
	for _, child in list do
		child.Parent = instance
	end
	return instance
end

local function label(text: string, color: Color3, order: number, size: number?): any
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.SourceSans,
		TextSize = size or 15,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = text,
		LayoutOrder = order,
	})
end

local function button(text: string, width: number, palette: any): any
	return make("TextButton", {
		Size = UDim2.fromOffset(width, 24),
		BackgroundColor3 = palette.button,
		BorderSizePixel = 0,
		Font = Enum.Font.SourceSansSemibold,
		TextSize = 15,
		TextColor3 = palette.text,
		Text = text,
		AutoButtonColor = true,
	}, { make("UICorner", { CornerRadius = UDim.new(0, 4) }) })
end

-- A text button that reads as a link, sized to its text.
local function linkButton(text: string, order: number): any
	return make("TextButton", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 18),
		Font = Enum.Font.SourceSans,
		TextSize = 14,
		TextColor3 = TONES.accent,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		LayoutOrder = order,
	})
end

local function list(padding: number): any
	return make("UIListLayout", { Padding = UDim.new(0, padding), SortOrder = Enum.SortOrder.LayoutOrder })
end

local function seconds(value: number?): string
	local s = value or 0
	return if s < 1 then `{math.floor(s * 1000 + 0.5)}ms` else string.format("%.1fs", s)
end

function Panel.new(parent: Instance, defaultAddress: string, handlers: Handlers): Panel
	local palette = colors()
	local running = false

	-- Top: address and Connect; the run controls; the status line.
	local addressBox = make("TextBox", {
		Size = UDim2.new(1, -88, 0, 24),
		BackgroundColor3 = palette.input,
		BorderSizePixel = 0,
		Font = Enum.Font.SourceSans,
		TextSize = 15,
		TextColor3 = palette.text,
		PlaceholderText = Connection.DEFAULT_ADDRESS,
		Text = defaultAddress,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, { make("UIPadding", { PaddingLeft = UDim.new(0, 6) }) })
	local connectButton = button("Connect", 80, palette)
	connectButton.Position = UDim2.new(1, -80, 0, 0)

	local runAllButton = button("Run all", 64, palette)
	local rerunButton = button("Rerun failed", 92, palette)
	local watchButton = button("Watch", 60, palette)
	local traceButton = button("Trace", 52, palette)
	local reportButton = button("Report", 60, palette)
	for order, control in { runAllButton, rerunButton, watchButton, traceButton, reportButton } do
		control.LayoutOrder = order
	end
	local controls = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.fromOffset(0, 30),
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Wraps = true,
		}),
		runAllButton,
		rerunButton,
		watchButton,
		traceButton,
		reportButton,
	})
	controls.AutomaticSize = Enum.AutomaticSize.Y

	local status = label("Start `playthrough serve` in your project, then Connect.", palette.muted, 0)

	-- Tabs and their pages.
	local testsTab = button("Tests", 70, palette)
	local coverageTab = button("Coverage", 80, palette)
	coverageTab.Position = UDim2.fromOffset(74, 0)
	local tabs = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24) }, { testsTab, coverageTab })

	local top = make("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(8, 8),
	}, {
		list(6),
		make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1 }, {
			addressBox,
			connectButton,
		}),
		(function()
			controls.Position = UDim2.new()
			controls.LayoutOrder = 2
			return controls
		end)(),
		(function()
			status.LayoutOrder = 3
			return status
		end)(),
		(function()
			tabs.LayoutOrder = 4
			return tabs
		end)(),
	})

	local function page(name: string): any
		return make("ScrollingFrame", {
			Name = name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 6,
		}, { list(6) })
	end
	local testsPage = page("Tests")
	local coveragePage = page("Coverage")
	coveragePage.Visible = false

	local root = make("Frame", {
		Name = "Playthrough",
		BackgroundColor3 = palette.background,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	}, { top, testsPage, coveragePage })

	-- The pages fill what the top leaves.
	local function layout()
		local height = top.AbsoluteSize.Y + 16
		for _, each in { testsPage, coveragePage } do
			each.Position = UDim2.fromOffset(8, height)
			each.Size = UDim2.new(1, -16, 1, -height - 8)
		end
	end
	top:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	local function showTab(name: string)
		testsPage.Visible = name == "tests"
		coveragePage.Visible = name == "coverage"
		testsTab.BackgroundColor3 = if name == "tests" then TONES.accent else palette.button
		coverageTab.BackgroundColor3 = if name == "coverage" then TONES.accent else palette.button
		if name == "coverage" then
			handlers.refreshCoverage()
		end
	end
	testsTab.BackgroundColor3 = TONES.accent

	-- One card per spec file; one row per test, found by name.
	type Row = { frame: any, mark: any, time: any, details: any, line: number? }
	type Card = { frame: any, summary: any, tests: any, rows: { [string]: Row }, run: any, spec: Connection.Spec }
	local cards: { [string]: Card } = {}
	local runButtons: { any } = {}

	local function addRow(card: Card, name: string, line: number?, order: number): Row
		local run = button("▶", 22, palette)
		table.insert(runButtons, run)
		local mark = make("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(16, 22),
			Position = UDim2.fromOffset(26, 0),
			Font = Enum.Font.SourceSansBold,
			TextSize = 15,
			TextColor3 = palette.muted,
			Text = MARKS.pending,
		})
		local title = make("TextButton", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -96, 0, 22),
			Position = UDim2.fromOffset(44, 0),
			Font = Enum.Font.SourceSans,
			TextSize = 15,
			TextColor3 = palette.text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = name,
			AutoButtonColor = false,
		})
		local time = make("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 22),
			Position = UDim2.new(1, -48, 0, 0),
			Font = Enum.Font.SourceSans,
			TextSize = 14,
			TextColor3 = palette.muted,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "",
		})
		local details = make("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -44, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Visible = false,
		}, { list(2), make("UIPadding", { PaddingLeft = UDim.new(0, 44) }) })
		local frame = make("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = card.tests,
		}, {
			list(2),
			make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0 }, {
				run,
				mark,
				title,
				time,
			}),
			details,
		})
		local row: Row = { frame = frame, mark = mark, time = time, details = details, line = line }
		run.Activated:Connect(function()
			if not running then
				handlers.runTest(card.spec, name)
			end
		end)
		title.Activated:Connect(function()
			handlers.openSpec(card.spec.file, row.line)
		end)
		card.rows[name] = row
		return row
	end

	local function setMark(row: Row, state: string)
		row.mark.Text = (MARKS :: any)[state] or MARKS.pending
		row.mark.TextColor3 = if state == "passed"
			then TONES.good
			elseif state == "failed" then TONES.bad
			elseif state == "flaky" then TONES.flaky
			else palette.muted
	end

	local function clearDetails(row: Row)
		for _, child in row.details:GetChildren() do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
		row.details.Visible = false
	end

	-- A failure's message, then a button for the spec line and for each game script it names.
	local function showFailure(card: Card, row: Row, test: any)
		clearDetails(row)
		row.details.Visible = true
		label(tostring(test.error or "failed"), TONES.bad, 0, 14).Parent = row.details
		local order = 1
		if test.line then
			local link = linkButton(`Open {card.spec.file}:{test.line}`, order)
			link.Parent = row.details
			link.Activated:Connect(function()
				handlers.openSpec(card.spec.file, test.line)
			end)
			order += 1
		end
		local text = tostring(test.error or "")
		for _, entry in test.logs or {} do
			text ..= "\n" .. tostring(entry.message)
		end
		for _, location in Locations.find(text) do
			local link = linkButton(`Open {location.text} in Studio`, order)
			link.Parent = row.details
			link.Activated:Connect(function()
				handlers.openScript(location)
			end)
			order += 1
		end
	end

	local self: Panel
	self = {
		setStatus = function(text: string, tone: Tone?)
			status.Text = text
			status.TextColor3 = if tone == "good"
				then TONES.good
				elseif tone == "bad" then TONES.bad
				elseif tone == "normal" then palette.text
				else palette.muted
		end,
		setSpecs = function(specs: { Connection.Spec }, listings: { [string]: Listing }?)
			for _, child in testsPage:GetChildren() do
				if child:IsA("Frame") then
					child:Destroy()
				end
			end
			table.clear(cards)
			table.clear(runButtons)
			for index, spec in specs do
				local run = button("▶", 22, palette)
				table.insert(runButtons, run)
				local name = make("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -28, 0, 22),
					Position = UDim2.fromOffset(28, 0),
					Font = Enum.Font.SourceSansSemibold,
					TextSize = 15,
					TextColor3 = palette.text,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Text = spec.file,
				})
				local summary = label("", palette.muted, 1, 14)
				local tests = make("Frame", {
					Name = "Tests",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = 2,
				}, { list(2) })
				local frame = make("Frame", {
					Name = spec.file,
					BackgroundColor3 = palette.card,
					BorderSizePixel = 0,
					Size = UDim2.new(1, -8, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = index,
					Parent = testsPage,
				}, {
					list(2),
					make("UICorner", { CornerRadius = UDim.new(0, 6) }),
					make("UIPadding", {
						PaddingLeft = UDim.new(0, 6),
						PaddingRight = UDim.new(0, 6),
						PaddingTop = UDim.new(0, 6),
						PaddingBottom = UDim.new(0, 6),
					}),
					make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0 }, {
						run,
						name,
					}),
					summary,
					tests,
				})
				local card: Card =
					{ frame = frame, summary = summary, tests = tests, rows = {}, run = run, spec = spec }
				cards[spec.file] = card
				run.Activated:Connect(function()
					if not running then
						handlers.runSpec(spec)
					end
				end)
				local listing = listings and listings[spec.file]
				if listing then
					if listing.error then
						summary.Text = listing.error
						summary.TextColor3 = TONES.bad
					else
						summary.Text = `{#listing.tests} test{if #listing.tests == 1 then "" else "s"}`
					end
					for order, test in listing.tests do
						addRow(card, test.name, test.line, order)
					end
				end
			end
		end,
		setRunning = function(value: boolean)
			running = value
			for _, control in { connectButton, runAllButton, rerunButton } do
				control.AutoButtonColor = not value
				control.TextTransparency = if value then 0.5 else 0
			end
			for _, run in runButtons do
				run.TextTransparency = if value then 0.5 else 0
			end
		end,
		markRunning = function(file: string, names: { string }?)
			local card = cards[file]
			if not card then
				return
			end
			card.summary.Text = "running..."
			card.summary.TextColor3 = palette.muted
			for name, row in card.rows do
				if names == nil or table.find(names, name) then
					setMark(row, "running")
				end
			end
		end,
		showResult = function(spec: Connection.Spec, result: any)
			local card = cards[spec.file]
			if not card then
				return
			end
			if result.error then
				card.summary.Text = `did not run: {result.error}`
				card.summary.TextColor3 = TONES.bad
				for _, row in card.rows do
					setMark(row, "pending")
				end
				return
			end
			local counts = { passed = 0, failed = 0, skipped = 0, flaky = 0 }
			local order = 0
			for _, test in result.tests do
				order += 1
				local row = card.rows[test.name] or addRow(card, test.name, nil, 1000 + order)
				local state = if test.flaky then "flaky" else test.status
				counts[state] += 1
				setMark(row, state)
				row.time.Text = if test.status == "skipped" then "" else seconds(test.seconds)
				if test.status == "failed" then
					showFailure(card, row, test)
				else
					clearDetails(row)
				end
			end
			local parts = {}
			for _, state in { "passed", "flaky", "failed", "skipped" } do
				if counts[state] > 0 then
					table.insert(parts, `{counts[state]} {state}`)
				end
			end
			card.summary.Text = `{table.concat(parts, " · ")} in {seconds(result.seconds)}`
			card.summary.TextColor3 = if counts.failed > 0 then TONES.bad else TONES.good
		end,
		setToggles = function(watching: boolean, tracing: boolean)
			watchButton.BackgroundColor3 = if watching then TONES.accent else palette.button
			watchButton.Text = if watching then "Watching" else "Watch"
			watchButton.Size = UDim2.fromOffset(if watching then 76 else 60, 24)
			traceButton.BackgroundColor3 = if tracing then TONES.accent else palette.button
		end,
		setCoverage = function(coverage: Connection.Coverage)
			for _, child in coveragePage:GetChildren() do
				if not child:IsA("UIListLayout") then
					child:Destroy()
				end
			end
			if #coverage.files == 0 then
				label(
					"No coverage yet. Run playthrough run --coverage (or test --coverage) in the terminal, then refresh.",
					palette.muted,
					0
				).Parent =
					coveragePage
			else
				local when = if coverage.at then os.date("%Y-%m-%d %H:%M", coverage.at) else "the last run"
				label(
					`{string.format("%.1f", coverage.percent or 0)}% of lines, from the {coverage.kind or ""} run of {when}. Click a script to open it at its first missed line.`,
					palette.muted,
					0,
					14
				).Parent =
					coveragePage
			end
			local refresh = linkButton("Refresh", 1)
			refresh.Parent = coveragePage
			refresh.Activated:Connect(handlers.refreshCoverage)
			for order, entry in coverage.files do
				local color = if entry.percent >= 90
					then TONES.good
					elseif entry.percent >= 60 then TONES.flaky
					else TONES.bad
				local row = make("TextButton", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 22),
					Text = "",
					LayoutOrder = order + 1,
					Parent = coveragePage,
				}, {
					make("TextLabel", {
						BackgroundTransparency = 1,
						Size = UDim2.fromOffset(56, 22),
						Font = Enum.Font.SourceSansSemibold,
						TextSize = 15,
						TextColor3 = color,
						TextXAlignment = Enum.TextXAlignment.Right,
						Text = string.format("%.1f%%", entry.percent),
					}),
					make("TextLabel", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, -64, 0, 22),
						Position = UDim2.fromOffset(64, 0),
						Font = Enum.Font.SourceSans,
						TextSize = 15,
						TextColor3 = if entry.instance then palette.text else palette.muted,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Text = `{entry.file}  ({entry.covered}/{entry.total})`,
					}),
				})
				row.Activated:Connect(function()
					handlers.openCoverage(entry)
				end)
			end
		end,
		address = function(): string
			return if addressBox.Text ~= "" then addressBox.Text else Connection.DEFAULT_ADDRESS
		end,
		root = root,
	}

	connectButton.Activated:Connect(function()
		if not running then
			handlers.connect(self.address())
		end
	end)
	runAllButton.Activated:Connect(function()
		if not running then
			handlers.runAll()
		end
	end)
	rerunButton.Activated:Connect(function()
		if not running then
			handlers.runFailed()
		end
	end)
	watchButton.Activated:Connect(handlers.toggleWatch)
	traceButton.Activated:Connect(handlers.toggleTrace)
	reportButton.Activated:Connect(handlers.showReport)
	testsTab.Activated:Connect(function()
		showTab("tests")
	end)
	coverageTab.Activated:Connect(function()
		showTab("coverage")
	end)
	return self
end

return Panel
