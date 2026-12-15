--!nonstrict
-- A module for the test generator's specs whose branches turn on what no one change of an
-- argument finds: a field equal to another argument, text its pattern matches, the settings of a
-- module it requires, a length it compares and state another call returned.
local Limits = require("./Limits")

local Guess = {}

function Guess.owner(trade, userId: number): string
	if trade.from == userId then
		return "mine"
	end
	return "theirs"
end

function Guess.year(text: string): number?
	local year = string.match(text, "^(%d%d%d%d)%-%d%d$")
	if year then
		return tonumber(year)
	end
	return nil
end

function Guess.fits(count: number): boolean
	return count <= Limits.capacity
end

function Guess.price(item: string): number
	local found = Limits.items[item]
	if found then
		return found.price
	end
	return 0
end

local SEATS = 5

function Guess.seat(guests: { string }): string
	if #guests >= SEATS then
		return "full"
	end
	return "room"
end

function Guess.label(message: any): string?
	local id = message.id
	if type(id) ~= "string" then
		return nil
	end
	return `#{id}`
end

export type Cart = { items: { [string]: number } }

function Guess.empty(): Cart
	return { items = {} }
end

function Guess.add(cart: Cart, item: string): Cart
	if cart.items[item] then
		return cart
	end
	local items = table.clone(cart.items)
	items[item] = 1
	return { items = items }
end

function Guess.count(cart: Cart, item: string): number
	return cart.items[item] or 0
end

return Guess
