--!strict
-- The address of `playthrough serve` and the Connect button.

local Connection = require("../../Net/Connection")
local Button = require("./Button")
local Create = require("../Create")
local Theme = require("../Theme")

local AddressBar = {}

export type AddressBar = { frame: Frame, connect: TextButton, address: () -> string }

function AddressBar.new(defaultAddress: string, order: number, onConnect: (address: string) -> ()): AddressBar
	local box = Create.new("TextBox", {
		Size = UDim2.new(1, -88, 0, Theme.size.control),
		BorderSizePixel = 0,
		Font = Theme.font.body,
		TextSize = Theme.textSize.body,
		PlaceholderText = Connection.DEFAULT_ADDRESS,
		Text = defaultAddress,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, { Create.new("UIPadding", { PaddingLeft = UDim.new(0, 6) }) })
	Theme.paint(box, "BackgroundColor3", "input")
	Theme.paint(box, "TextColor3", "text")

	local function address(): string
		return if box.Text ~= "" then box.Text else Connection.DEFAULT_ADDRESS
	end
	local connect = Button.new("Connect", 80, function()
		onConnect(address())
	end)
	connect.Position = UDim2.new(1, -80, 0, 0)

	return { frame = Create.line(Theme.size.control, order, { box, connect }), connect = connect, address = address }
end

return AddressBar
