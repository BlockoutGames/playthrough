--!strict
-- Builds a GUI tree for client specs: Lune's Instances have no engine to lay them out, so the
-- properties the engine computes (AbsoluteSize, TextBounds, TextFits) get plain defaults here.

local function gui(class: string, properties: { [string]: any }?, children: { Instance }?): any
	local instance: any = Instance.new(class)
	if instance:IsA("GuiObject") then
		instance.AbsoluteSize = Vector2.new(200, 50)
	end
	if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
		instance.TextFits = true
		instance.TextBounds = Vector2.new(100, 14)
		instance.TextSize = 14
		instance.BackgroundTransparency = 1
		instance.TextColor3 = Color3.new(0, 0, 0)
	end
	for name, value in (properties or {}) :: { [string]: any } do
		instance[name] = value
	end
	-- Lune does not derive ContentText from Text as the engine does.
	if (instance:IsA("TextLabel") or instance:IsA("TextButton")) and properties and properties.Text then
		instance.ContentText = properties.Text
	end
	for _, child in (children or {}) :: { Instance } do
		child.Parent = instance
	end
	return instance
end

return gui
