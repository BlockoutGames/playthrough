-- A module written for Roblox: it finds its sibling through `script`, as Jest-Lua projects do.
local Round = require(script.Parent.Round)

local Price = {}

function Price.withTax(amount, rate)
	return Round.cents(amount * (1 + rate))
end

function Price.double(amount)
	return amount * 2
end

function Price.format(amount, symbol)
	return symbol(amount) .. tostring(amount)
end

function Price.quote(amount)
	return { total = amount, currency = "coins" }
end

return Price
