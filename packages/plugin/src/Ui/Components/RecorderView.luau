--!strict
-- The Recorder page in the edit place: how to record, the last recording as code to copy, and
-- saving it as a spec file in the project (through playthrough serve) or as a ModuleScript.
-- Recording itself happens in the play session's own window.

local Button = require("./Button")
local CodeBox = require("./CodeBox")
local Create = require("../Create")
local Label = require("./Label")
local Theme = require("../Theme")

local RecorderView = {}

RecorderView.INTRO = "Press Play, then Record in the Playthrough Recorder window of the game. Click, type and "
	.. "trigger prompts as a player would; Check text adds an assertion. Stop the game and the recording shows here."

export type Actions = { load: () -> (), save: () -> (), saveSpec: () -> () }

-- Returns the function that shows a recording's source on `page`.
function RecorderView.new(page: ScrollingFrame, actions: Actions): (source: string?) -> ()
	Label.new(RecorderView.INTRO, "muted", 0).Parent = page
	local load = Button.new("Load last recording", 140, actions.load)
	local saveSpec = Button.new("Save as spec", 100, actions.saveSpec)
	saveSpec.Position = UDim2.fromOffset(146, 0)
	local save = Button.new("Save as script", 110, actions.save)
	save.Position = UDim2.fromOffset(252, 0)
	Create.line(Theme.size.control, 1, { load, saveSpec, save }).Parent = page
	Label.new(CodeBox.HINT, "muted", 2, Theme.textSize.small).Parent = page
	local code = CodeBox.new("", 3)
	code.Parent = page
	return function(source: string?)
		code.Text = source or ""
	end
end

return RecorderView
