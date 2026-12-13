--!strict
-- The Picker page: the best locators for the picked element, each as code to copy with the reason
-- it was chosen.

local CodeBox = require("./CodeBox")
local Label = require("./Label")
local Page = require("./Page")
local Picker = require("../../Model/Picker")
local Theme = require("../Theme")

local PickerView = {}

-- Returns the function that shows a pick on `page`; `intro` says how to pick.
function PickerView.new(
	page: ScrollingFrame,
	intro: string
): (candidates: { Picker.Candidate }?, problem: string?) -> ()
	local function show(candidates: { Picker.Candidate }?, problem: string?)
		Page.clear(page)
		Label.new(intro, "muted", 0).Parent = page
		if problem then
			Label.new(problem, "bad", 1).Parent = page
		end
		if not candidates or #candidates == 0 then
			return
		end
		for index, candidate in candidates do
			Label.new(
				`{index}. {candidate.reason}`,
				if index == 1 then "text" else "muted",
				index * 2,
				Theme.textSize.small
			).Parent =
				page
			CodeBox.new(`player:{candidate.code}`, index * 2 + 1).Parent = page
		end
		Label.new(`{CodeBox.HINT} player is session:client(n).`, "muted", 100, Theme.textSize.small).Parent = page
	end
	show(nil)
	return show
end

return PickerView
