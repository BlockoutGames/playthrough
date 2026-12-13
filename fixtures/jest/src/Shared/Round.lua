local Round = {}

function Round.cents(value)
	return math.floor(value * 100 + 0.5) / 100
end

return Round
