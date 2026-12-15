--!strict
-- Roblox's instance tree as unit specs in Lune see it: the project's instances from the Rojo (or
-- Argon) sourcemap, built as Lune's own Roblox instances (@lune/roblox). `script`, `game` and
-- `workspace` have Roblox's members (names, Parent, children, attributes, FindFirstChild,
-- GetChildren, GetDescendants, IsA, Clone, Destroy), and `Instance.new` trees can be parented
-- into them. `require` of a module instance loads the file it was built from.
--
-- Lune's instances hold properties, not the engine behind them: no signals (Changed, ChildAdded,
-- GetPropertyChangedSignal), no physics, and a part's Position and CFrame are not linked.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local paths = require("../util/paths")
local place = require("../studio/place")

local instances = {}

export type Node = { name: string, className: string, filePaths: { string }?, children: { Node }? }

export type Tree = {
	game: any,
	scriptOf: (file: string) -> any?, -- the instance a file became, or nil when it is not in the tree
	fileOf: (instance: any) -> string?, -- the module file behind an instance, or nil
	nameOf: (instance: any) -> string?, -- the instance's name, or nil for anything else
	root: Node, -- the sourcemap it was built from, for worlds that build their own
	signalBehavior: string?, -- the project's Workspace.SignalBehavior, when it sets one
	-- A ModuleScript the code made at run time: its full name and Source, or nil (worlds only).
	sourceOf: ((instance: any) -> (string?, string?))?,
}

-- Set on a game whose WaitForChild gives an empty child for one that is missing (for listing
-- tests, which must not depend on what the game builds as it runs).
local LENIENT = "PlaythroughLenient"

-- Lune's instances have no WaitForChild. Nothing appears later in Lune: a child that is not there
-- now never will be.
function instances.waitForChild(self: any, name: string): any
	local child = self:FindFirstChild(name)
	if child then
		return child
	end
	if (self:FindFirstAncestorWhichIsA("DataModel") or self):GetAttribute(LENIENT) then
		local made = roblox.Instance.new("Folder")
		made.Name = name
		made.Parent = self
		return made
	end
	error(`WaitForChild: {name} is not a child of {self:GetFullName()}`, 2)
end
-- Registered once per process: a spec may load this module again, and the first copy's stays.
pcall(roblox.implementMethod, "Instance", "WaitForChild", instances.waitForChild)

local function sourceFile(node: Node): string?
	for _, file in (node.filePaths or {}) :: { string } do
		if string.match(file, "%.luau?$") then
			return paths.normalize(file)
		end
	end
	return nil
end

-- An instance of the node's class: the service, under the game; a Folder for a class Lune
-- cannot make.
local function make(node: Node, parent: any): any
	if parent.ClassName == "DataModel" then
		local found, service = pcall(parent.GetService, parent, node.className)
		if found then
			return service
		end
	end
	local made, instance = pcall(roblox.Instance.new, node.className)
	return if made then instance else roblox.Instance.new("Folder")
end

function instances.new(root: Node, lenient: boolean?, signalBehavior: string?): Tree
	local game = roblox.Instance.new("DataModel")
	game.Name = root.name
	local byFile: { [string]: any } = {}
	local fileOf: { [any]: string } = {}
	game:SetAttribute(LENIENT, lenient == true)

	local function build(node: Node, parent: any)
		local instance = make(node, parent)
		instance.Name = node.name
		instance.Parent = parent
		local file = sourceFile(node)
		if file then
			byFile[file] = instance
			fileOf[instance] = file
		end
		for _, child in (node.children or {}) :: { Node } do
			build(child, instance)
		end
	end
	for _, child in (root.children or {}) :: { Node } do
		build(child, game)
	end

	return {
		game = game,
		scriptOf = function(file: string): any?
			return byFile[paths.normalize(file)]
		end,
		fileOf = function(instance: any): string?
			return fileOf[instance]
		end,
		nameOf = function(instance: any): string?
			return if typeof(instance) == "Instance" then instance.Name else nil
		end,
		root = root,
		signalBehavior = signalBehavior,
	}
end

-- The project's tree, for specs written for Roblox (require(script.Parent.Module)), or why there
-- is none: a project with no builder installed still runs its path-based specs.
function instances.fromProject(project: string, builder: string, lenient: boolean?): (Tree?, string?)
	if not fs.isFile(project) then
		return nil, `there is no project file at {project}`
	end
	local made, map = pcall(place.sourcemap, project, builder)
	if not made then
		return nil, tostring(map)
	end
	local ok, config = pcall(serde.decode, "json" :: "json", fs.readFile(project))
	local workspace = if ok
			and type(config) == "table"
			and type(config.tree) == "table"
		then config.tree.Workspace
		else nil
	local properties = if type(workspace) == "table" then workspace["$properties"] else nil
	local behavior = if type(properties) == "table" then properties.SignalBehavior else nil
	return instances.new(map, lenient, if type(behavior) == "string" then behavior else nil), nil
end

return instances
