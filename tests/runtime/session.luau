--!strict
-- A Playthrough session inside worlds, for the runtime's server and client specs: a server world
-- with the server harness's Session on its channel, and client worlds running the client harness,
-- joined over that channel as in a Studio test. What only Studio has is stubbed here: the top bar
-- and the window are in place, VirtualInput records what it is sent, and PlayerGui answers which
-- elements are under a point from the rects the spec gave them (topmost, last drawn, first).
local Playthrough = require("../../packages/runtime/src")

local session = {}

session.RUNTIME = "packages/runtime/src"
session.INSET = Vector2.new(0, 58)

export type Sent = { method: string, args: { any } }

-- ReplicatedStorage.Playthrough with its Root, in `world`.
local function folderIn(world: any): any
	local folder = world.Instance.new("Folder")
	folder.Name = "Playthrough"
	world.Instance.new("Folder", folder).Name = "Root"
	folder.Parent = world.game:GetService("ReplicatedStorage")
	return folder
end

-- A server world with ReplicatedStorage.Playthrough and its Root, as the runner builds the place.
function session.place(): (any, any)
	local world = Playthrough.world()
	return world, folderIn(world)
end

-- A server world and its session, before any client joins, logging as the server harness does.
-- Returns the world, the session and the log's entries.
function session.server(specPath: { string }?): (any, any, { any })
	local world, folder = session.place()
	local Session = world:require(`{session.RUNTIME}/Server/Session.luau`)
	local logs = world:require(`{session.RUNTIME}/Server/Logs.luau`).start()
	local channel = world.Instance.new("RemoteEvent")
	channel.Name = "Channel"
	local made = Session.new(channel, specPath or { "Spec" }, logs.add, logs.entries)
	channel.Parent = folder
	return world, made, logs.entries
end

-- Builds GUI in a client world: `ui(class, properties, children)`. Engine-owned values
-- (AbsolutePosition, AbsoluteSize, TextBounds, TextFits) are set as the engine would, through
-- world:set; every GuiObject gets a 200x50 rect at the origin, and text that fits, unless the spec
-- says otherwise.
function session.builder(world: any): (className: string, properties: { [string]: any }?, children: { any }?) -> any
	return function(className: string, properties: { [string]: any }?, children: { any }?): any
		local instance = world.Instance.new(className)
		if instance:IsA("GuiObject") then
			world:set(instance, "AbsolutePosition", Vector2.zero)
			world:set(instance, "AbsoluteSize", Vector2.new(200, 50))
			if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
				world:set(instance, "TextFits", true)
				world:set(instance, "TextBounds", Vector2.new(100, 14))
			end
		elseif instance:IsA("ScreenGui") then
			world:set(instance, "AbsolutePosition", Vector2.zero)
			world:set(instance, "AbsoluteSize", Vector2.new(1280, 662))
		end
		for name, value in (properties or {}) :: { [string]: any } do
			world:set(instance, name, value)
		end
		for _, child in (children or {}) :: { any } do
			child.Parent = instance
		end
		return instance
	end
end

-- What a click at a point reaches: the shown GuiObjects whose rect holds it, last drawn first.
local function objectsAt(gui: any, x: number, y: number): { any }
	local found = {}
	for _, item in gui:GetDescendants() do
		if item:IsA("GuiObject") then
			local shown = item.Visible
			local node = item.Parent
			while shown and node and node ~= gui do
				shown = if node:IsA("GuiObject")
					then node.Visible
					elseif node:IsA("LayerCollector") then node.Enabled
					else true
				node = node.Parent
			end
			local min, max = item.AbsolutePosition, item.AbsolutePosition + item.AbsoluteSize
			if shown and x >= min.X and y >= min.Y and x < max.X and y < max.Y then
				table.insert(found, 1, item)
			end
		end
	end
	return found
end

-- Puts Studio's part of a client in `world`: the window, the top bar, VirtualInput and hit tests.
-- Returns what VirtualInput is sent.
local function prepare(world: any): { Sent }
	world:set(world.game.Workspace.CurrentCamera, "ViewportSize", Vector2.new(1280, 720))
	world:set(world.game:GetService("GuiService"), "TopbarInset", Rect.new(0, 0, 1280, session.INSET.Y))
	world:stub("GuiService", "GetGuiInset", function()
		return session.INSET, Vector2.zero
	end)
	world:stub("PlayerGui", "GetGuiObjectsAtPosition", function(gui: any, x: number, y: number)
		return objectsAt(gui, x, y)
	end)
	local sent: { Sent } = {}
	local device = setmetatable({}, {
		__index = function(_, method: string)
			return function(_: any, ...: any)
				table.insert(sent, { method = method, args = { ... } })
			end
		end,
	})
	world:stub("UserInputService", "CreateVirtualInput", function()
		return device
	end)
	return sent
end

-- A client world on its own, ready for input, with a builder for its screen (session.builder).
function session.screen(): (any, (className: string, properties: { [string]: any }?, children: { any }?) -> any, { Sent })
	local world = Playthrough.world({ side = "client" })
	return world, session.builder(world), prepare(world)
end

-- A client world joined to `server`, its harness started, after the window and the top bar are
-- in place. Its channel comes when the server's does, as replication would bring it. Returns the
-- world, its ReplicatedStorage.Playthrough, and what its VirtualInput was sent, in order.
-- `before(world, folder)` runs before the harness starts.
function session.client(server: any, before: ((world: any, folder: any) -> ())?): (any, any, { Sent })
	local world = Playthrough.world({ side = "client", server = server })
	local folder = folderIn(world)
	local there = server.game:GetService("ReplicatedStorage"):WaitForChild("Playthrough")
	local function mirror(child: any)
		if child.Name == "Channel" and not folder:FindFirstChild("Channel") then
			world.Instance.new("RemoteEvent", folder).Name = "Channel"
		end
	end
	there.ChildAdded:Connect(mirror)
	for _, child in there:GetChildren() do
		mirror(child)
	end
	local sent = prepare(world)
	if before then
		before(world, folder)
	end
	local Harness = world:require(`{session.RUNTIME}/Client/Harness.luau`)
	world.game:GetService("RunService").Heartbeat:Once(function()
		Harness.start(folder)
	end)
	return world, folder, sent
end

return session
