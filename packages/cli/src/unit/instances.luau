--!strict
-- Roblox's instance tree as unit specs in Lune see it, from the Rojo (or Argon) sourcemap: enough
-- for code written for Roblox to find its modules. `script`, `game`, `.Name`, `.ClassName`,
-- `.Parent`, a child by name, FindFirstChild, WaitForChild, GetChildren, GetService, IsA and
-- GetFullName; `require` of an instance found that way loads the file it was built from.
-- Nothing else of an instance is there: pure modules need no more.

local fs = require("@lune/fs")
local paths = require("../util/paths")
local place = require("../project/place")

local instances = {}

export type Node = { name: string, className: string, filePaths: { string }?, children: { Node }? }

export type Tree = {
	game: any,
	scriptOf: (file: string) -> any?, -- the instance a file became, or nil when it is not in the tree
	fileOf: (instance: any) -> string?, -- the module file behind an instance, or nil
	nameOf: (instance: any) -> string?, -- the instance's name, or nil for anything else
}

-- `lenient` (for listing tests, which must not depend on what the game builds as it runs): a
-- WaitForChild of a missing child gets an empty one instead of an error.
function instances.new(root: Node, lenient: boolean?): Tree
	local nodeOf: { [any]: Node } = {}
	local proxyOf: { [Node]: any } = {}
	local parentOf: { [Node]: Node } = {}
	local byFile: { [string]: Node } = {}

	local function sourceFile(node: Node): string?
		for _, file in (node.filePaths or {}) :: { string } do
			if string.match(file, "%.luau?$") then
				return paths.normalize(file)
			end
		end
		return nil
	end

	local function index(node: Node)
		local file = sourceFile(node)
		if file then
			byFile[file] = node
		end
		for _, child in (node.children or {}) :: { Node } do
			parentOf[child] = node
			index(child)
		end
	end
	index(root)

	local function fullName(node: Node): string
		local names = {}
		local current: Node? = node
		while current and current ~= root do
			table.insert(names, 1, current.name)
			current = parentOf[current]
		end
		return if #names == 0 then root.name else table.concat(names, ".")
	end

	local function childNamed(node: Node, name: string): Node?
		for _, child in (node.children or {}) :: { Node } do
			if child.name == name then
				return child
			end
		end
		return nil
	end

	local proxy: (node: Node) -> any

	local function add(node: Node, name: string, className: string): Node
		local made: Node = { name = name, className = className, children = {} }
		node.children = node.children or {}
		table.insert(node.children :: { Node }, made)
		parentOf[made] = node
		return made
	end

	local function found(self: any, name: string, method: string): Node
		local node = nodeOf[self]
		local child = childNamed(node, name)
		if not child then
			error(`{method}: {name} is not a child of {fullName(node)} in the sourcemap`, 3)
		end
		return child
	end

	local methods = {
		FindFirstChild = function(self: any, name: string): any?
			local child = childNamed(nodeOf[self], name)
			return if child then proxy(child) else nil
		end,
		-- Nothing appears later in Lune: a child that is not there now never will be.
		WaitForChild = function(self: any, name: string): any
			if lenient then
				return proxy(childNamed(nodeOf[self], name) or add(nodeOf[self], name, "Instance"))
			end
			return proxy(found(self, name, "WaitForChild"))
		end,
		-- A service the sourcemap leaves out (Players, RunService) is there, empty, as in Roblox.
		GetService = function(self: any, name: string): any
			return proxy(childNamed(nodeOf[self], name) or add(nodeOf[self], name, name))
		end,
		GetChildren = function(self: any): { any }
			local children = {}
			for _, child in (nodeOf[self].children or {}) :: { Node } do
				table.insert(children, proxy(child))
			end
			return children
		end,
		IsA = function(self: any, className: string): boolean
			return nodeOf[self].className == className
		end,
		GetFullName = function(self: any): string
			return fullName(nodeOf[self])
		end,
	}

	function proxy(node: Node): any
		local existing = proxyOf[node]
		if existing then
			return existing
		end
		local object = setmetatable({}, {
			__index = function(_, key: any): any
				if key == "Name" then
					return node.name
				elseif key == "ClassName" then
					return node.className
				elseif key == "Parent" then
					local parent = parentOf[node]
					return if parent then proxy(parent) else nil
				end
				local method = (methods :: any)[key]
				if method then
					return method
				end
				-- Roblox errors on an unknown member; nil here, so code that probes a value's fields
				-- (expect does) works, and a require of it says the module is missing.
				local child = childNamed(node, tostring(key))
				return if child then proxy(child) else nil
			end,
			__tostring = function(): string
				return node.name
			end,
		})
		proxyOf[node] = object
		nodeOf[object] = node
		return object
	end

	return {
		game = proxy(root),
		scriptOf = function(file: string): any?
			local node = byFile[paths.normalize(file)]
			return if node then proxy(node) else nil
		end,
		fileOf = function(instance: any): string?
			local node = nodeOf[instance]
			return if node then sourceFile(node) else nil
		end,
		nameOf = function(instance: any): string?
			local node = nodeOf[instance]
			return if node then node.name else nil
		end,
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
	return instances.new(map, lenient), nil
end

return instances
