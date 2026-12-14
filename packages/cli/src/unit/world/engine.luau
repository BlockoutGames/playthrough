--!strict
-- The engine of one world: its DataModel (built from the project's sourcemap as Lune instances),
-- its signals and the membrane code sees it through, on its cloud's clock. The built-ins (builtins/) stand
-- in for services on top of it.

local roblox: any = require("@lune/roblox")
local Cloud = require("./cloud")
local Membrane = require("./membrane")
local Scheduler = require("./scheduler")
local Signal = require("./signal")
local instances = require("../instances")

local engine = {}

export type Side = "server" | "client"

export type Peer = { engine: Engine, player: any }

export type Engine = {
	side: Side,
	game: any, -- the DataModel, a Lune instance
	tree: instances.Tree,
	cloud: Cloud.Cloud,
	membrane: Membrane.Membrane,
	scheduler: Scheduler.Scheduler,
	hub: Signal.Hub,
	frames: { (dt: number) -> () }, -- run each frame, in order
	-- The worlds this one's remotes reach: a client's server, a server's clients, each with the
	-- client's Player in the server world.
	link: { server: Peer?, clients: { Peer } },
	closing: { () -> () }, -- run by world:close
	output: { { kind: string, text: string } }, -- what the world's code printed, for world:output
	service: (name: string) -> any, -- a service's proxy
	builtin: (class: string, methods: { [string]: Membrane.Method }) -> (),
}

-- `behavior` is the place's Workspace.SignalBehavior ("Immediate", "Deferred"), or nil for Roblox's default.
function engine.new(root: instances.Node, side: Side, behavior: string?, cloud: Cloud.Cloud): Engine
	local tree = instances.new(root)
	local game = tree.game
	-- What a live server reads where Lune has no value: a JobId of its own and an unpublished place.
	game.JobId = string.format("%08x-0000-4000-8000-%012x", math.random(0, 0x7fffffff), math.random(0, 0x7fffffff))
	game.PlaceId = 0
	local workspace = game:GetService("Workspace")
	if behavior then
		workspace.SignalBehavior = roblox.Enum.SignalBehavior[behavior]
	end
	local scheduler = cloud.scheduler
	local hub = Signal.hub(scheduler, function()
		return workspace.SignalBehavior == roblox.Enum.SignalBehavior.Immediate
	end)
	local membrane = Membrane.new(game, hub, scheduler)
	local self: Engine = {
		side = side,
		game = game,
		tree = tree,
		cloud = cloud,
		membrane = membrane,
		scheduler = scheduler,
		hub = hub,
		frames = {},
		link = { clients = {} },
		closing = {},
		output = {},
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
	table.insert(cloud.frames, self.frames)
	return self
end

return engine
