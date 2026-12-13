--!strict
-- The Playthrough plugin's entry: the toolbar button and the dock widget, the app inside it, and
-- cleanup when the plugin unloads. What the plugin does is in App.

local App = require("@self/App")
local Theme = require("@self/Ui/Theme")

-- The type definitions leave out Plugin's plugin-only methods.
local host: any = plugin

local toolbar = host:CreateToolbar("Playthrough")
local toggle = toolbar:CreateButton("Playthrough", "Run your Playthrough specs in this place", "")
toggle.ClickableWhenViewportHidden = true

local widget = host:CreateDockWidgetPluginGuiAsync(
	"Playthrough",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 380, 560, 280, 240)
)
widget.Title = "Playthrough"
toggle:SetActive(widget.Enabled)
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	toggle:SetActive(widget.Enabled)
end)

local app = App.new(host, widget)
local themeChanged = Theme.follow()

host.Unloading:Connect(function()
	app.destroy()
	if themeChanged then
		themeChanged:Disconnect()
	end
end)
