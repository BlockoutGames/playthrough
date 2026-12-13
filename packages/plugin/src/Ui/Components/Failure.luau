--!strict
-- Under a failed test: its message, then a link to the spec line and one to each game script the
-- error names, which opens it in Studio.

local Label = require("./Label")
local LinkButton = require("./LinkButton")
local Locations = require("../../Locations")
local Results = require("../../Model/Results")
local Theme = require("../Theme")
local Types = require("../../Model/Types")

local Failure = {}

export type Actions = {
	openSpec: (line: number?) -> (),
	openScript: (location: Locations.Location) -> (),
}

-- Fills `details` (an empty stack) with the failure of `test` from spec `file`.
function Failure.fill(details: Instance, file: string, test: Types.Test, actions: Actions)
	Label.new(tostring(test.error or "failed"), "bad", 0, Theme.textSize.small).Parent = details
	local order = 1
	if test.line then
		local link = LinkButton.new(`Open {file}:{test.line}`, order, function()
			actions.openSpec(test.line)
		end)
		link.Parent = details
		order += 1
	end
	for _, location in Locations.find(Results.failureText(test)) do
		local link = LinkButton.new(`Open {location.text} in Studio`, order, function()
			actions.openScript(location)
		end)
		link.Parent = details
		order += 1
	end
end

return Failure
