--!strict
-- The demo game's interface, built in plain instances: a top bar with Shop and Collect buttons,
-- the player's coins and the server's total, a shop window with a list and a close button,
-- a name form, and buttons on a sign, a floor pad and a billboard in the world. Every piece a
-- spec reaches has a TestId attribute or readable text.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("DemoRemotes")

local function make(className: string, properties: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className)
	for key, value in properties do
		if key == "TestId" then
			instance:SetAttribute("TestId", value)
		else
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	return instance
end

local function button(name: string, text: string, position: UDim2, testId: string?): TextButton
	return make("TextButton", {
		Name = name,
		Text = text,
		TestId = testId,
		Size = UDim2.fromOffset(140, 44),
		Position = position,
		BackgroundColor3 = Color3.fromRGB(48, 120, 255),
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 20,
	})
end

local gui = make("ScreenGui", { Name = "DemoGui", ResetOnSpawn = false, IgnoreGuiInset = false })

local shopButton = button("ShopButton", "Shop", UDim2.fromOffset(20, 20), "open-shop")
local collectButton = button("CollectButton", "Collect", UDim2.fromOffset(180, 20), "collect")
local coinsLabel = make("TextLabel", {
	Name = "Coins",
	TestId = "coins",
	Text = "Coins: 0",
	Size = UDim2.fromOffset(160, 44),
	Position = UDim2.fromOffset(340, 20),
	TextSize = 20,
})
local totalLabel = make("TextLabel", {
	Name = "Total",
	TestId = "total",
	Text = "Total: 0",
	Size = UDim2.fromOffset(160, 44),
	Position = UDim2.fromOffset(520, 20),
	TextSize = 20,
})

-- The shop: hidden until opened; the list scrolls, so the last item needs scrolling to reach.
local list = make("ScrollingFrame", {
	Name = "Items",
	Size = UDim2.new(1, -20, 1, -110),
	Position = UDim2.fromOffset(10, 60),
	CanvasSize = UDim2.fromOffset(0, 20 * 56),
	ScrollBarThickness = 8,
}, { make("UIListLayout", { Padding = UDim.new(0, 8) }) })
for index = 1, 20 do
	local item = button(`Item{index}`, `Sword {index}`, UDim2.new(), `item-{index}`)
	item.Size = UDim2.new(1, -16, 0, 48)
	item.LayoutOrder = index
	item.Parent = list
end
local bought = make("TextLabel", {
	Name = "Bought",
	TestId = "bought",
	Text = "",
	Size = UDim2.new(1, -20, 0, 36),
	Position = UDim2.new(0, 10, 1, -44),
	TextSize = 18,
})
local closeButton = button("CloseButton", "Close", UDim2.new(1, -150, 0, 8), "close-shop")
local buyDisabled = button("Locked", "Locked", UDim2.fromOffset(10, 8), "locked")
buyDisabled.Interactable = false
local shop = make("Frame", {
	Name = "Shop",
	TestId = "shop",
	Visible = false,
	Size = UDim2.fromOffset(420, 460),
	Position = UDim2.fromOffset(20, 90),
}, {
	make("TextLabel", {
		Name = "Title",
		Text = "Shop",
		Size = UDim2.fromOffset(120, 44),
		Position = UDim2.fromOffset(160, 8),
		TextSize = 24,
	}),
	closeButton,
	buyDisabled,
	list,
	bought,
})

-- The name form: type a name, press Enter or Save, and the greeting appears.
local nameBox = make("TextBox", {
	Name = "NameBox",
	TestId = "name",
	PlaceholderText = "Your name",
	Text = "",
	ClearTextOnFocus = false,
	Size = UDim2.fromOffset(240, 44),
	Position = UDim2.fromOffset(460, 90),
	TextSize = 20,
})
local saveButton = button("SaveButton", "Save", UDim2.fromOffset(710, 90), "save-name")
local greeting = make("TextLabel", {
	Name = "Greeting",
	TestId = "greeting",
	Text = "",
	Visible = false,
	Size = UDim2.fromOffset(390, 44),
	Position = UDim2.fromOffset(460, 140),
	TextSize = 20,
})

for _, child in { shopButton, collectButton, coinsLabel, totalLabel, shop, nameBox, saveButton, greeting } do
	child.Parent = gui
end
gui.Parent = player:WaitForChild("PlayerGui")

shopButton.Activated:Connect(function()
	shop.Visible = true
end)
closeButton.Activated:Connect(function()
	shop.Visible = false
end)
for _, item in list:GetChildren() do
	if item:IsA("TextButton") then
		item.Activated:Connect(function()
			bought.Text = `Bought {item.Text}`
		end)
	end
end
collectButton.Activated:Connect(function()
	remotes.Collect:FireServer()
end)

local function greet()
	if nameBox.Text ~= "" then
		greeting.Text = `Hello, {nameBox.Text}!`
		greeting.Visible = true
	end
end
saveButton.Activated:Connect(greet)
nameBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		greet()
	end
end)

local function refresh()
	coinsLabel.Text = `Coins: {player:GetAttribute("Coins") or 0}`
	totalLabel.Text = `Total: {ReplicatedStorage:GetAttribute("Total") or 0}`
end
player:GetAttributeChangedSignal("Coins"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("Total"):Connect(refresh)
refresh()

-- Interfaces in the world, in PlayerGui with an Adornee as Roblox needs for them to take clicks:
-- a sign's front and back, a pad on the floor, and a billboard over the kiosk. Each button sits
-- off centre, so a click placed on the wrong side of a face would miss it.
local function worldButton(testId: string, position: UDim2): TextButton
	local pressed = make("TextButton", {
		Name = testId,
		TestId = testId,
		Text = "Press",
		Size = UDim2.fromScale(0.5, 0.5),
		Position = position,
		TextScaled = true,
	})
	pressed.Activated:Connect(function()
		pressed.Text = "Pressed"
	end)
	return pressed
end

local sign = workspace:WaitForChild("Sign")
make("SurfaceGui", { Name = "SignFront", Adornee = sign, Face = Enum.NormalId.Back, Parent = player.PlayerGui }, {
	worldButton("sign-press", UDim2.fromScale(0.5, 0)),
	make(
		"TextLabel",
		{ Name = "Welcome", Text = "Welcome", Size = UDim2.fromScale(0.5, 0.5), Position = UDim2.fromScale(0, 0.5) }
	),
})
make("SurfaceGui", { Name = "SignBack", Adornee = sign, Face = Enum.NormalId.Front, Parent = player.PlayerGui }, {
	make("TextButton", { Name = "Behind", TestId = "sign-behind", Text = "Behind", Size = UDim2.fromScale(1, 1) }),
})
make(
	"SurfaceGui",
	{ Name = "PadTop", Adornee = workspace:WaitForChild("Pad"), Face = Enum.NormalId.Top, Parent = player.PlayerGui },
	{
		worldButton("pad-press", UDim2.fromScale(0, 0)),
	}
)
make("BillboardGui", {
	Name = "KioskBoard",
	Adornee = workspace:WaitForChild("Kiosk"),
	Size = UDim2.fromOffset(160, 60),
	StudsOffset = Vector3.new(0, 4, 0),
	Active = true,
	Parent = player.PlayerGui,
}, {
	worldButton("kiosk-ping", UDim2.fromScale(0.5, 0.5)),
})
