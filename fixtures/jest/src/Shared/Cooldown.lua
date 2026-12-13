-- A module written for Roblox that waits: an ability that recharges after a delay.
local Cooldown = {}
Cooldown.__index = Cooldown

function Cooldown.new(seconds)
	return setmetatable({ seconds = seconds, ready = true, usedAt = nil }, Cooldown)
end

function Cooldown:use(onReady)
	if not self.ready then
		return false
	end
	self.ready = false
	self.usedAt = os.clock()
	task.delay(self.seconds, function()
		self.ready = true
		onReady()
	end)
	return true
end

function Cooldown:remaining()
	return if self.ready then 0 else self.seconds - (os.clock() - self.usedAt)
end

return Cooldown
