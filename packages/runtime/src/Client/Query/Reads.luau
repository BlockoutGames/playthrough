--!strict
-- Reads of the screen a test asks for without waiting: how many match, whether one is visible,
-- its text, an attribute, a property, where it is.

local Locator = require("../../Shared/Locator")
local Query = require("./Query")

local Reads = {}

type Step = Query.Step

local single = Query.single

local queries: { [string]: (steps: { Step }, params: { [string]: any }) -> any } = {
	count = function(steps)
		return #Query.resolve(steps)
	end,
	isVisible = function(steps)
		local element = single(steps)
		return element ~= nil and Query.visibility(element) ~= nil
	end,
	isEnabled = function(steps)
		local element = single(steps)
		return element ~= nil and Query.enabled(element)
	end,
	textContent = function(steps)
		local element, why = single(steps)
		if not element then
			error(`textContent {Locator.describe(steps)}: {why}`, 0)
		end
		return Query.textOf(element)
	end,
	allTexts = function(steps)
		local texts = {}
		for _, element in Query.resolve(steps) do
			table.insert(texts, Query.textOf(element))
		end
		return texts
	end,
	getAttribute = function(steps, params)
		local element, why = single(steps)
		if not element then
			error(`getAttribute {Locator.describe(steps)}: {why}`, 0)
		end
		return element:GetAttribute(params.name)
	end,
	getProperty = function(steps, params)
		local element, why = single(steps)
		if not element then
			error(`getProperty {Locator.describe(steps)}: {why}`, 0)
		end
		return (element :: any)[params.name]
	end,
	boundingBox = function(steps)
		local element = single(steps)
		if not element then
			return nil
		end
		local rect = Query.visibility(element)
		return if rect
			then { x = rect.min.X, y = rect.min.Y, width = rect.max.X - rect.min.X, height = rect.max.Y - rect.min.Y }
			else nil
	end,
}

function Reads.read(name: string, steps: { Step }, params: { [string]: any }): any
	local query = queries[name]
	assert(query, `unknown query {name}`)
	return query(steps, params)
end

return Reads
