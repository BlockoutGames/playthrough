--!strict
-- The Playthrough plugin's entry: the toolbar button and the dock widget, the app inside it, and
-- cleanup when the plugin unloads. Studio loads plugins in the edit place and again in each play
-- session's DataModels: a play client gets the recorder (PlayApp), the rest the test explorer (App).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local App = require("@self/App")
local PlayApp = require("@self/PlayApp")
local Theme = require("@self/Ui/Theme")

-- The type definitions leave out Plugin's plugin-only methods.
local host: any = plugin

local playClient = RunService:IsRunning() and RunService:IsClient()
if playClient then
	-- A session a Playthrough run started has the harness in it: no recorder in its windows.
	for _, child in ReplicatedStorage:GetChildren() do
		if child:GetAttribute("PlaythroughHarness") == true then
			return
		end
	end
end

local toolbar = host:CreateToolbar("Playthrough")
-- Textures that ship with Studio (content/textures), so the plugin needs no uploaded image.
local toggle = if playClient
	then toolbar:CreateButton(
		"Recorder",
		"Record what you do in this play session as a Playthrough spec",
		"rbxasset://textures/ui/RecordDown.png"
	)
	else toolbar:CreateButton(
		"Playthrough",
		"Run your Playthrough specs in this place",
		"rbxasset://textures/ui/LegacyRbxGui/popup_greenCheckCircle.png"
	)
toggle.ClickableWhenViewportHidden = true

local widget = if playClient
	then host:CreateDockWidgetPluginGuiAsync(
		"PlaythroughRecorder",
		DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, true, false, 360, 420, 300, 240)
	)
	else host:CreateDockWidgetPluginGuiAsync(
		"Playthrough",
		DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 380, 560, 280, 240)
	)
widget.Title = if playClient then "Playthrough Recorder" else "Playthrough"
toggle:SetActive(widget.Enabled)
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	toggle:SetActive(widget.Enabled)
end)

local app: { destroy: () -> () } = if playClient then PlayApp.new(host, widget) else App.new(host, widget)
local themeChanged = Theme.follow()

host.Unloading:Connect(function()
	app.destroy()
	if themeChanged then
		themeChanged:Disconnect()
	end
end)
