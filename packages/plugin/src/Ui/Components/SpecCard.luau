--!strict
-- One spec file: a run button and its name, a summary line, and a row per test, found by name.

local Button = require("./Button")
local Create = require("../Create")
local Format = require("../../Model/Format")
local Label = require("./Label")
local Locations = require("../../Locations")
local TestRow = require("./TestRow")
local Theme = require("../Theme")
local Types = require("../../Model/Types")

local SpecCard = {}

export type Actions = {
	runSpec: (spec: Types.Spec) -> (),
	runTest: (spec: Types.Spec, name: string) -> (),
	openSpec: (file: string, line: number?) -> (),
	openScript: (location: Locations.Location) -> (),
}
export type Card = {
	frame: Frame,
	-- The card's run button and each row's, to dim during a run.
	runButtons: () -> { TextButton },
	setListing: (listing: Types.Listing) -> (),
	markRunning: (names: { string }?) -> (),
	showResult: (result: Types.Result) -> (),
}

function SpecCard.new(spec: Types.Spec, order: number, actions: Actions): Card
	local run = Button.new("▶", 22, function()
		actions.runSpec(spec)
	end)
	local name = Create.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -28, 0, Theme.size.row),
		Position = UDim2.fromOffset(28, 0),
		Font = Theme.font.strong,
		TextSize = Theme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = spec.file,
	})
	Theme.paint(name, "TextColor3", "text")
	local summary = Label.new("", "muted", 1, Theme.textSize.small)
	local tests = Create.new("Frame", {
		Name = "Tests",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	}, { Create.list(2) })
	local frame = Create.new("Frame", {
		Name = spec.file,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, {
		Create.list(2),
		Create.new("UICorner", { CornerRadius = UDim.new(0, 6) }),
		Create.new("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 6),
		}),
		Create.line(Theme.size.row, 0, { run, name }),
		summary,
		tests,
	})
	Theme.paint(frame, "BackgroundColor3", "card")

	local rows: { [string]: TestRow.Row } = {}
	local function addRow(test: string, line: number?, rowOrder: number): TestRow.Row
		local row = TestRow.new(test, line, rowOrder, {
			run = function()
				actions.runTest(spec, test)
			end,
			openSpec = function(at: number?)
				actions.openSpec(spec.file, at)
			end,
			openScript = actions.openScript,
		})
		row.frame.Parent = tests
		rows[test] = row
		return row
	end

	return {
		frame = frame,
		runButtons = function()
			local list = { run }
			for _, row in rows do
				table.insert(list, row.run)
			end
			return list
		end,
		setListing = function(listing: Types.Listing)
			Label.set(summary, Format.listing(listing))
			for index, test in listing.tests do
				addRow(test.name, test.line, index)
			end
		end,
		markRunning = function(names: { string }?)
			Label.set(summary, "running...", "muted")
			for test, row in rows do
				if names == nil or table.find(names, test) then
					row.setState("running")
				end
			end
		end,
		showResult = function(result: Types.Result)
			Label.set(summary, Format.summary(result))
			if result.error then
				for _, row in rows do
					row.setState("pending")
				end
				return
			end
			for index, test in result.tests do
				-- A test the listing did not have (a name made at run time) goes after the rest.
				local row = rows[test.name] or addRow(test.name, nil, 1000 + index)
				row.showTest(spec.file, test)
			end
		end,
	}
end

return SpecCard
