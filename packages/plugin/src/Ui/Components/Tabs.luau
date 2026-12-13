--!strict
-- A row of tabs; the chosen one shows in the accent colour. The first is chosen at the start.

local Button = require("./Button")
local Create = require("../Create")
local Theme = require("../Theme")

local Tabs = {}

export type Tab = { id: string, label: string, width: number }

function Tabs.new(order: number, tabs: { Tab }, onSelect: (id: string) -> ()): Frame
	local buttons: { [string]: TextButton } = {}
	local function choose(id: string)
		for other, button in buttons do
			Button.setOn(button, other == id)
		end
		onSelect(id)
	end
	local x = 0
	local children = {}
	for _, tab in tabs do
		local button = Button.new(tab.label, tab.width, function()
			choose(tab.id)
		end)
		button.Position = UDim2.fromOffset(x, 0)
		x += tab.width + 4
		buttons[tab.id] = button
		table.insert(children, button)
	end
	Button.setOn(buttons[tabs[1].id], true)
	return Create.line(Theme.size.control, order, children)
end

return Tabs
