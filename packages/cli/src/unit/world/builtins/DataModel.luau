--!strict
-- The game itself in a world. Keeps: BindToClose, whose functions world:close runs, each in its
-- own thread, after every player has left, moving the clock on until they return or 30 seconds
-- pass, as Roblox waits for them. Does not claim the frames a real shutdown still runs.

local Engine = require("../engine")

return function(engine: Engine.Engine)
	local bound: { () -> () } = {}
	engine.builtin("DataModel", {
		BindToClose = function(_, callback: () -> ())
			assert(engine.side == "server", "BindToClose can only be called on the server")
			table.insert(bound, callback)
		end,
	})
	table.insert(engine.closing, function()
		local running = 0
		for _, callback in bound do
			running += 1
			engine.scheduler.spawn(function()
				local ok, problem = pcall(callback :: any)
				running -= 1
				if not ok then
					error(problem, 0)
				end
			end)
		end
		local waited = 0
		while running > 0 and waited < 30 do
			engine.scheduler.advance(1 / 60)
			waited += 1 / 60
		end
	end)
end
