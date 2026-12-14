--!strict
-- The game itself in a world. Keeps: BindToClose, whose functions world:close runs, each in its
-- own thread, after every player has left. Does not claim shutdown timing or the 30-second limit.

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
		for _, callback in bound do
			engine.scheduler.spawn(callback)
		end
	end)
end
