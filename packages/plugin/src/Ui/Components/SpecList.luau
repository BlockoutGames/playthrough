--!strict
-- The Tests page: a card per spec file, in the order serve lists them.

local Page = require("./Page")
local SpecCard = require("./SpecCard")
local Types = require("../../Model/Types")

local SpecList = {}

export type SpecList = {
	setSpecs: (specs: { Types.Spec }, listings: { [string]: Types.Listing }?) -> (),
	setRunning: (running: boolean) -> (),
	markRunning: (file: string, names: { string }?) -> (),
	showResult: (spec: Types.Spec, result: Types.Result) -> (),
}

function SpecList.new(page: ScrollingFrame, actions: SpecCard.Actions): SpecList
	local cards: { [string]: SpecCard.Card } = {}
	return {
		setSpecs = function(specs: { Types.Spec }, listings: { [string]: Types.Listing }?)
			Page.clear(page)
			table.clear(cards)
			for index, spec in specs do
				local card = SpecCard.new(spec, index, actions)
				card.frame.Parent = page
				cards[spec.file] = card
				local listing = listings and listings[spec.file]
				if listing then
					card.setListing(listing)
				end
			end
		end,
		setRunning = function(running: boolean)
			for _, card in cards do
				for _, run in card.runButtons() do
					run.TextTransparency = if running then 0.5 else 0
				end
			end
		end,
		markRunning = function(file: string, names: { string }?)
			local card = cards[file]
			if card then
				card.markRunning(names)
			end
		end,
		showResult = function(spec: Types.Spec, result: Types.Result)
			local card = cards[spec.file]
			if card then
				card.showResult(result)
			end
		end,
	}
end

return SpecList
