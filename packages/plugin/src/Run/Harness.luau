--!strict
-- Puts what a run needs into the open place (the folder in ReplicatedStorage with the specs and
-- the runtime, and the two harness scripts) and takes it out again. Every instance it adds is
-- tagged, so a leftover from a run Studio stopped is found and removed, and nothing of the
-- game's own is ever touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Connection = require("../Net/Connection")

local Harness = {}

local TAG = "PlaythroughHarness"

export type Inserted = { root: Instance, instances: { Instance } }

local function build(node: Connection.Node): Instance
	local instance = Instance.new(node.className :: any)
	instance.Name = node.name
	if node.source then
		(instance :: any).Source = node.source
	end
	for _, child in node.children do
		build(child).Parent = instance
	end
	return instance
end

local function starterScripts(): Instance
	return StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts")
		or StarterPlayer:WaitForChild("StarterPlayerScripts")
end

-- Removes every instance an earlier run added and left behind.
function Harness.clean()
	for _, parent in { ReplicatedStorage, ServerScriptService, starterScripts() } do
		for _, child in parent:GetChildren() do
			if child:GetAttribute(TAG) == true then
				child:Destroy()
			end
		end
	end
end

function Harness.insert(harness: Connection.Harness): Inserted
	Harness.clean()
	if ReplicatedStorage:FindFirstChild(harness.folder.name) then
		error(`ReplicatedStorage already has a {harness.folder.name}; rename it so Playthrough can add its own`, 0)
	end
	local folder = build(harness.folder)
	local server = build(harness.server)
	local client = build(harness.client)
	for _, instance in { folder, server, client } do
		instance:SetAttribute(TAG, true)
	end
	folder.Parent = ReplicatedStorage
	server.Parent = ServerScriptService
	client.Parent = starterScripts()
	return { root = folder:FindFirstChild("Root") :: Instance, instances = { folder, server, client } }
end

function Harness.remove(inserted: Inserted)
	for _, instance in inserted.instances do
		instance:Destroy()
	end
end

return Harness
