--!strict
-- The Tests and Coverage tabs; the chosen one shows in the accent colour.

local Button = require("./Button")
local Create = require("../Create")
local Theme = require("../Theme")

local Tabs = {}

export type Tab = "tests" | "coverage"

function Tabs.new(order: number, onSelect: (tab: Tab) -> ()): Frame
	local tests: TextButton, coverage: TextButton
	local function choose(tab: Tab)
		Button.setOn(tests, tab == "tests")
		Button.setOn(coverage, tab == "coverage")
		onSelect(tab)
	end
	tests = Button.new("Tests", 70, function()
		choose("tests")
	end)
	coverage = Button.new("Coverage", 80, function()
		choose("coverage")
	end)
	coverage.Position = UDim2.fromOffset(74, 0)
	Button.setOn(tests, true)
	return Create.line(Theme.size.control, order, { tests, coverage })
end

return Tabs
