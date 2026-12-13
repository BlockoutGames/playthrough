--!strict
-- Getting the player's screen ready for input: Roblox's top bar in place, and Roblox's chat out of
-- the way unless the spec asks for it.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local Protocol = require("../Shared/Protocol")

local Screen = {}

-- Seconds to wait for the top bar; a game without one goes on after.
local TOPBAR_TIMEOUT = 10
-- Frames for layouts that follow the inset change.
local SETTLE_FRAMES = 5

-- Roblox's chat window and bar are drawn over the game's interface and shown or faded by focus
-- and timing; input cannot pass through them. Hidden unless the server sets ShowChat.
function Screen.followChatOption(folder: Instance)
	local function apply()
		local show = folder:GetAttribute(Protocol.SHOW_CHAT) == true
		local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if window then
			window.Enabled = show
		end
		if bar then
			bar.Enabled = show
		end
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, show)
	end
	apply()
	folder:GetAttributeChangedSignal(Protocol.SHOW_CHAT):Connect(apply)
end

-- Waits until Roblox's top bar has taken its space. Until then every ScreenGui sits higher than
-- the positions the engine reports (by the inset), so the first click of a session would miss.
function Screen.waitForTopbar()
	local deadline = os.clock() + TOPBAR_TIMEOUT
	while GuiService.TopbarInset.Height == 0 and os.clock() < deadline do
		RunService.RenderStepped:Wait()
	end
	for _ = 1, SETTLE_FRAMES do
		RunService.RenderStepped:Wait()
	end
end

return Screen
