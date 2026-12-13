--!strict
-- Live recording in a play session's client. Studio loads plugins in the Play client's DataModel
-- too, so the plugin there sees the player's own GUI and world. Each thing the player does becomes
-- a Recorder event, located the moment it happens, before the game's handler changes the screen.

local Players = game:GetService("Players")
local Pick = require("./Pick")
local Recorder = require("../Model/Recorder")

local Hooks = {}

-- A world instance's names from its service, for WaitForChild in the spec.
local function path(instance: Instance): { string }
	local names = {}
	local node: Instance? = instance
	while node and node.Parent ~= game do
		table.insert(names, 1, node.Name)
		node = node.Parent
	end
	if node then
		table.insert(names, 1, node.ClassName)
	end
	return names
end

local function standing(): Recorder.Point?
	local character = Players.LocalPlayer.Character
	if not character then
		return nil
	end
	local position = character:GetPivot().Position
	return { x = position.X, y = position.Y, z = position.Z }
end

local function locate(instance: Instance): string?
	local found = Pick.read(instance)
	return if found[1] then found[1].code else nil
end

-- The part clickPart aims at for a ClickDetector: its parent, or a model's primary part.
local function partOf(detector: ClickDetector): BasePart?
	local parent = detector.Parent
	if parent and parent:IsA("BasePart") then
		return parent
	elseif parent and parent:IsA("Model") then
		return parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- Starts recording into `onEvent`; `ignore()` is true for a click the plugin's own picking used.
-- Returns the function that stops it.
function Hooks.start(onEvent: (Recorder.Event) -> (), ignore: () -> boolean): () -> ()
	local player = Players.LocalPlayer
	-- shortcut: connections of destroyed instances stay listed until stop; fine for a recording of minutes.
	local connections: { RBXScriptConnection } = {}
	-- Located on press or focus: the game may change a button's text when it is clicked.
	local located: { [Instance]: string? } = setmetatable({}, { __mode = "k" }) :: any
	local before: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
	local function on(signal: RBXScriptSignal, handler: (...any) -> ())
		table.insert(connections, signal:Connect(handler))
	end

	local function watch(instance: Instance)
		if instance:IsA("GuiButton") then
			on(instance.InputBegan, function(input: InputObject)
				local kind = input.UserInputType
				if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
					located[instance] = locate(instance)
				end
			end)
			on(instance.Activated, function()
				local locator = located[instance] or locate(instance)
				located[instance] = nil
				if locator and not ignore() then
					onEvent({ kind = "click", locator = locator })
				end
			end)
		elseif instance:IsA("TextBox") then
			on(instance.Focused, function()
				before[instance] = instance.Text
				located[instance] = locate(instance)
			end)
			on(instance.FocusLost, function(enterPressed: boolean)
				local locator = located[instance] or locate(instance)
				if locator and (instance.Text ~= before[instance] or enterPressed) then
					onEvent({ kind = "fill", locator = locator, text = instance.Text, submit = enterPressed })
				end
			end)
		elseif instance:IsA("ProximityPrompt") then
			on(instance.Triggered, function(who: Player)
				if who == player then
					onEvent({ kind = "prompt", path = path(instance), at = standing() })
				end
			end)
		elseif instance:IsA("ClickDetector") then
			on(instance.MouseClick, function(who: Player)
				local part = partOf(instance)
				if who == player and part then
					onEvent({ kind = "clickPart", path = path(part), at = standing() })
				end
			end)
		end
	end

	local playerGui = player:WaitForChild("PlayerGui")
	for _, root in { playerGui, workspace } do
		for _, descendant in root:GetDescendants() do
			watch(descendant)
		end
		on(root.DescendantAdded, watch)
	end

	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end
end

return Hooks
