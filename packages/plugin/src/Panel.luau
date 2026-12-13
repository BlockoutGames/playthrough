--!strict
-- The Playthrough panel: the address of `playthrough serve`, Connect and Run all, then each spec
-- file with a run button and, after a run, its tests passed, failed or skipped with each
-- failure's message. Plain instances, coloured from Studio's theme.

local Connection = require("./Connection")

local Panel = {}

export type Handlers = {
	connect: (address: string) -> (),
	runAll: () -> (),
	runOne: (spec: Connection.Spec) -> (),
}

export type Panel = {
	setStatus: (text: string, tone: Tone?) -> (),
	setSpecs: (specs: { Connection.Spec }) -> (),
	setRunning: (running: boolean) -> (),
	showResult: (spec: Connection.Spec, result: any) -> (),
	address: () -> string,
	root: Frame,
}

export type Tone = "normal" | "good" | "bad" | "muted"

local TONES: { [string]: Color3 } = {
	good = Color3.fromRGB(46, 160, 67),
	bad = Color3.fromRGB(218, 54, 51),
	skipped = Color3.fromRGB(210, 153, 34),
}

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

local function label(text: string, color: Color3, order: number): TextLabel
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.SourceSans,
		TextSize = 15,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = text,
		LayoutOrder = order,
	})
end

local function button(text: string, width: number, palette: any): TextButton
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

function Panel.new(parent: Instance, defaultAddress: string, handlers: Handlers): Panel
	local palette = colors()
	local running = false

	local addressBox = make("TextBox", {
		Size = UDim2.new(1, -176, 0, 24),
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
	connectButton.Position = UDim2.new(1, -168, 0, 0)
	local runAllButton = button("Run all", 80, palette)
	runAllButton.Position = UDim2.new(1, -80, 0, 0)
	local status = label("Start `playthrough serve` in your project, then Connect.", palette.muted, 0)
	status.Position = UDim2.fromOffset(0, 30)

	local bar = make("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, 56),
		Position = UDim2.fromOffset(8, 8),
	}, { addressBox, connectButton, runAllButton, status })

	local list = make("ScrollingFrame", {
		Name = "Specs",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 68),
		Size = UDim2.new(1, -16, 1, -76),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
	}, { make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })

	local root = make("Frame", {
		Name = "Playthrough",
		BackgroundColor3 = palette.background,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	}, { bar, list })

	local rows: { [string]: { results: Frame, summary: TextLabel, run: TextButton } } = {}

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
		setSpecs = function(specs: { Connection.Spec })
			for _, child in list:GetChildren() do
				if child:IsA("Frame") then
					child:Destroy()
				end
			end
			table.clear(rows)
			for index, spec in specs do
				local run = button("Run", 48, palette)
				local name = label(spec.file, palette.text, 0)
				name.Size = UDim2.new(1, -56, 0, 0)
				name.Position = UDim2.fromOffset(56, 4)
				local summary = label("", palette.muted, 1)
				local results = make("Frame", {
					Name = "Results",
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -8, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = 2,
				}, {
					make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
					make("UIPadding", { PaddingLeft = UDim.new(0, 8) }),
				})
				make("Frame", {
					Name = spec.file,
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = index,
					Parent = list,
				}, {
					make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
					make("Frame", {
						Name = "Header",
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, 26),
						LayoutOrder = 0,
					}, { run :: any, name }),
					summary,
					results,
				})
				run.Activated:Connect(function()
					if not running then
						handlers.runOne(spec)
					end
				end)
				rows[spec.file] = { results = results, summary = summary, run = run }
			end
		end,
		setRunning = function(value: boolean)
			running = value
			for _, control in { connectButton, runAllButton } do
				control.AutoButtonColor = not value
				control.TextTransparency = if value then 0.5 else 0
			end
			for _, row in rows do
				row.run.TextTransparency = if value then 0.5 else 0
			end
		end,
		showResult = function(spec: Connection.Spec, result: any)
			local row = rows[spec.file]
			if not row then
				return
			end
			for _, child in row.results:GetChildren() do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			if result.error then
				row.summary.Text = `did not run: {result.error}`
				row.summary.TextColor3 = TONES.bad
				return
			end
			local passed, failed, skipped = 0, 0, 0
			for order, test in result.tests do
				local mark, color
				if test.status == "passed" then
					passed += 1
					mark, color = "✓", TONES.good
				elseif test.status == "failed" then
					failed += 1
					mark, color = "✗", TONES.bad
				else
					skipped += 1
					mark, color = "-", TONES.skipped
				end
				label(`{mark} {test.name}`, color, order * 2).Parent = row.results
				if test.error then
					label(tostring(test.error), palette.muted, order * 2 + 1).Parent = row.results
				end
			end
			row.summary.Text =
				`{passed} passed, {failed} failed{if skipped > 0 then `, {skipped} skipped` else ""} in {string.format(
					"%.1f",
					result.seconds or 0
				)}s`
			row.summary.TextColor3 = if failed > 0 then TONES.bad else TONES.good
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
	return self
end

return Panel
