--!strict
-- The engine of one world: its DataModel (built from the project's sourcemap as Lune instances),
-- its clock, its signals and the membrane code sees it through. The built-ins (builtins/) stand
-- in for services on top of it.

local roblox: any = require("@lune/roblox")
local Membrane = require("./membrane")
local Scheduler = require("./scheduler")
local Signal = require("./signal")
local instances = require("../instances")

local engine = {}

export type Side = "server" | "client"

export type Engine = {
	side: Side,
	game: any, -- the DataModel, a Lune instance
	tree: instances.Tree,
	membrane: Membrane.Membrane,
	scheduler: Scheduler.Scheduler,
	hub: Signal.Hub,
	frames: { (dt: number) -> () }, -- run each frame, in order
	closing: { () -> () }, -- run by world:close
	service: (name: string) -> any, -- a service's proxy
	builtin: (class: string, methods: { [string]: Membrane.Method }) -> (),
}

-- `behavior` is the place's Workspace.SignalBehavior ("Immediate", "Deferred"), or nil for Roblox's default.
function engine.new(root: instances.Node, side: Side, behavior: string?): Engine
	local tree = instances.new(root)
	local game = tree.game
	local workspace = game:GetService("Workspace")
	if behavior then
		workspace.SignalBehavior = roblox.Enum.SignalBehavior[behavior]
	end
	local scheduler = Scheduler.new()
	local hub = Signal.hub(scheduler, function()
		return workspace.SignalBehavior == roblox.Enum.SignalBehavior.Immediate
	end)
	local membrane = Membrane.new(game, hub, scheduler)
	local self: Engine = {
		side = side,
		game = game,
		tree = tree,
		membrane = membrane,
		scheduler = scheduler,
		hub = hub,
		frames = {},
		closing = {},
		service = function(name: string): any
			return membrane.wrap(game:GetService(name))
		end,
		builtin = function(class: string, methods: { [string]: Membrane.Method })
			local into = membrane.builtins[class] or {}
			membrane.builtins[class] = into
			for name, method in methods do
				into[name] = method
			end
		end,
	}
	return self
end

return engine
