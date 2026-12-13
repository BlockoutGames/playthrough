--!strict
-- The plugin in a play session's client (Studio's Play, or a client of a local server test): the
-- recorder and the picker, live. The recording is saved to the plugin's settings as it grows, so
-- the edit place's panel shows it after Stop (a script made here would vanish with the session).

local Selection = game:GetService("Selection")
local UserInputService = game:GetService("UserInputService")
local Hooks = require("./Record/Hooks")
local Pick = require("./Record/Pick")
local PlayPanel = require("./Ui/PlayPanel")
local Recorder = require("./Model/Recorder")

local PlayApp = {}

-- A click the picker used also activates what it landed on; that activation is not recorded.
local PICK_GRACE = 1

function PlayApp.new(host: any, parent: Instance): { destroy: () -> () }
	local events: { Recorder.Event } = {}
	local stop: (() -> ())? = nil
	local picking: ("locator" | "text")? = nil
	local pickedAt = -math.huge
	local panel: PlayPanel.PlayPanel

	local function update()
		local source = Recorder.generate(events)
		panel.setCode(source)
		pcall(host.SetSetting, host, Recorder.SETTING, source)
	end

	local function add(event: Recorder.Event)
		Recorder.add(events, event)
		update()
	end

	local function picked(target: Instance, mode: "locator" | "text")
		local candidates, text, problem = Pick.read(target)
		if mode == "locator" then
			panel.showPick(candidates, problem)
			panel.setStatus(`Picked {target:GetFullName()}: its locators are on the Picker tab.`, "text")
		elseif candidates[1] then
			add({ kind = "expectText", locator = candidates[1].code, text = text })
			panel.setStatus(`Added a check that it shows "{text}".`, "good")
		else
			panel.setStatus(problem or "Could not locate it.", "bad")
		end
	end

	panel = PlayPanel.new(parent, {
		toggleRecording = function()
			if stop then
				stop()
				stop = nil
				panel.setStatus("Stopped. Stop the game to see the recording in the Playthrough panel too.", "muted")
			else
				stop = Hooks.start(add, function()
					return os.clock() - pickedAt < PICK_GRACE
				end)
				panel.setStatus("Recording: play as a player would.", "bad")
			end
			panel.setRecording(stop ~= nil)
		end,
		pick = function()
			picking = "locator"
			panel.setStatus("Click an element in the game to pick it.", "text")
		end,
		checkText = function()
			picking = "text"
			panel.setStatus("Click the element whose text the test should check.", "text")
		end,
		clear = function()
			table.clear(events)
			update()
			panel.setStatus("Cleared the recording.", "muted")
		end,
	})
	-- Not saved yet: the last session's recording stays in the setting until this one records.
	panel.setCode(Recorder.generate(events))

	local connections = {
		UserInputService.InputBegan:Connect(function(input: InputObject)
			local mode: ("locator" | "text")? = picking
			if not mode or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			picking = nil
			pickedAt = os.clock()
			local target = Pick.underMouse()
			if target then
				picked(target, mode)
			else
				panel.setStatus("Nothing of the game's GUI is under the pointer there.", "bad")
			end
		end),
		Selection.SelectionChanged:Connect(function()
			local selected = Selection:Get()[1]
			if selected and selected:IsA("GuiObject") then
				picked(selected, "locator")
			end
		end),
	}

	return {
		destroy = function()
			if stop then
				stop()
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			panel.root:Destroy()
		end,
	}
end

return PlayApp
