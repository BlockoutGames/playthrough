--!strict
-- Builds the test place: the game's own Rojo (or Argon) build, plus
--   ReplicatedStorage.Playthrough.Root   the spec folder and the runtime, at the same relative
--                                        paths they have in the repository, so a spec's
--                                        require("../DevPackages/Playthrough") resolves in
--                                        Roblox exactly as it does on disk;
--   ServerScriptService.PlaythroughServer and StarterPlayerScripts.PlaythroughClient
--                                        two lines each, starting the runtime's harness.
-- The game's files are never changed: everything is written under .playthrough/work/.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local embedded = require("../embedded")
local paths = require("../util/paths")

local place = {}

place.WORK = ".playthrough/work"

type Mount = { segments: { string }, source: string }

-- Runs the builder: Rojo or Argon, which take the same arguments for build and sourcemap.
local function exec(builder: string, arguments: { string })
	local ok, result = pcall(process.exec, builder, arguments)
	if not ok then
		error(
			`could not run {builder} ({result}); install it with Rokit and run playthrough from the project folder`,
			0
		)
	end
	if not result.ok then
		error(`{builder} {table.concat(arguments, " ")} failed:\n{result.stderr}{result.stdout}`, 0)
	end
end

-- Where the runtime comes from: the project's own Wally install when it has one (so the specs
-- and the harness share one copy), otherwise the copy built into this executable.
function place.runtimeMount(runtime: string): (Mount, string)
	local segments = paths.segments(runtime)
	assert(#segments >= 1, "runtime must name the module specs require, e.g. DevPackages/Playthrough")
	if fs.isFile(runtime .. ".luau") or fs.isFile(runtime .. ".lua") or fs.isDir(runtime) then
		local parent = table.clone(segments)
		table.remove(parent)
		if #parent == 0 then
			return { segments = segments, source = runtime }, "project"
		end
		return { segments = parent, source = table.concat(parent, "/") }, "project"
	end
	local files = embedded.runtime
	if files == nil then
		error(`no runtime at {runtime} and none built in; run from a bundled build (lune run bundle)`, 0)
	end
	local folder = paths.join(place.WORK, "runtime", segments[#segments])
	if fs.isDir(folder) then
		fs.removeDir(folder)
	end
	fs.writeDir(folder)
	for name, source in files do
		local file = paths.join(folder, name)
		local directory = paths.segments(file)
		table.remove(directory)
		fs.writeDir(table.concat(directory, "/")) -- the runtime's subfolders (Shared, Server, Client)
		fs.writeFile(file, source)
	end
	return { segments = segments, source = folder }, "built-in"
end

-- A Rojo project whose root Folder holds each mount at its segments.
local function mountProject(mounts: { Mount }): string
	local tree: { [string]: any } = { ["$className"] = "Folder" }
	for _, mount in mounts do
		local node = tree
		for index, name in mount.segments do
			if index == #mount.segments then
				if node[name] ~= nil then
					error(`{table.concat(mount.segments, "/")} is mounted twice; keep specs and runtime apart`, 0)
				end
				-- Paths in a project file are relative to it; it lives in .playthrough/work/.
				node[name] = { ["$path"] = paths.relative(place.WORK, mount.source) }
			else
				node[name] = node[name] or { ["$className"] = "Folder" }
				node = node[name]
				if node["$path"] then
					error(
						`{table.concat(mount.segments, "/")} sits inside another mount; keep specs and runtime apart`,
						0
					)
				end
			end
		end
	end
	return serde.encode("json", { name = "Root", tree = tree }, true)
end

local function harness(runtime: { string }, last: string): string
	local lines = {
		"-- Added by Playthrough to the test build only.",
		'local folder = game:GetService("ReplicatedStorage"):WaitForChild("Playthrough")',
		'local node = folder:WaitForChild("Root")',
	}
	for _, name in runtime do
		table.insert(lines, `node = node:WaitForChild({string.format("%q", name)})`)
	end
	table.insert(lines, last)
	return table.concat(lines, "\n")
end

local function child(parent: any, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local created = roblox.Instance.new(className)
	created.Name = name
	created.Parent = parent
	return created
end

export type Built = { file: string, runtimeFrom: string, instrumented: number }

-- What Playthrough adds to a game, unparented: the folder for ReplicatedStorage (Root, with the
-- specs and the runtime, and the DataStores module), and the two harness scripts. The test build
-- puts them in the place file; the Studio plugin puts them in the open place for a run.
export type Harness = { folder: any, server: any, client: any, runtimeFrom: string }

function place.harness(builder: string, specs: string, runtime: string): Harness
	if not fs.isDir(place.WORK) then
		fs.writeDir(place.WORK)
	end
	local runtimeMount, runtimeFrom = place.runtimeMount(runtime)
	local mounts = { { segments = paths.segments(specs), source = specs }, runtimeMount }
	local mountFile = paths.join(place.WORK, "mount.project.json")
	fs.writeFile(mountFile, mountProject(mounts))
	local mountModel = paths.join(place.WORK, "mount.rbxm")
	exec(builder, { "build", mountFile, "--output", mountModel })

	local folder = roblox.Instance.new("Folder")
	folder.Name = "Playthrough"
	local root = roblox.deserializeModel(fs.readFile(mountModel))[1]
	root.Name = "Root"
	root.Parent = folder

	local runtimePath = paths.segments(runtime)
	local server = roblox.Instance.new("Script")
	server.Name = "PlaythroughServer"
	server.Source = harness(runtimePath, "require(node).runServer(folder)")
	local client = roblox.Instance.new("LocalScript")
	client.Name = "PlaythroughClient"
	client.Source = harness(runtimePath, "require(node).runClient(folder)")

	-- The saves the game uses in a test build: ReplicatedStorage.Playthrough.DataStores.
	local dataStores = roblox.Instance.new("ModuleScript")
	dataStores.Name = "DataStores"
	dataStores.Source = harness(runtimePath, "return require(node).dataStores()")
	dataStores.Parent = folder

	return { folder = folder, server = server, client = client, runtimeFrom = runtimeFrom }
end

-- The project's sourcemap from the builder: each instance with the files it came from, as paths
-- from the current folder (the builder gives them from the project file's folder).
function place.sourcemap(projectFile: string, builder: string): any
	if not fs.isDir(place.WORK) then
		fs.writeDir(place.WORK)
	end
	local mapFile = paths.join(place.WORK, "sourcemap.json")
	exec(builder, { "sourcemap", projectFile, "--output", mapFile })
	local folder = string.match(paths.normalize(projectFile), "^(.*)/[^/]*$")
	local function rebase(node: any)
		for index, file in node.filePaths or {} do
			node.filePaths[index] = paths.normalize(if folder then paths.join(folder, file) else file)
		end
		for _, inner in node.children or {} do
			rebase(inner)
		end
	end
	local map = serde.decode("json", fs.readFile(mapFile))
	rebase(map)
	return map
end

-- Swaps the source of each script built from a file in `replace` (coverage's instrumented
-- copies). The builder's sourcemap says which file each instance came from; returns how many
-- changed.
local function replaceSources(game: any, builder: string, projectFile: string, replace: { [string]: string }): number
	local changed = 0
	local function visit(node: any, instance: any)
		for _, filePath in node.filePaths or {} do
			local source = replace[paths.normalize(filePath)]
			if source and instance:IsA("LuaSourceContainer") then
				instance.Source = source
				changed += 1
			end
		end
		local used: { [any]: boolean } = {}
		for _, childNode in node.children or {} do
			for _, candidate in instance:GetChildren() do
				if
					not used[candidate]
					and candidate.Name == childNode.name
					and candidate.ClassName == childNode.className
				then
					used[candidate] = true
					visit(childNode, candidate)
					break
				end
			end
		end
	end
	visit(place.sourcemap(projectFile, builder), game)
	return changed
end

-- Builds the test place and returns its path. `replace` swaps the sources of the game's own
-- scripts (for --coverage); the specs and the runtime are never changed. `builder` is "rojo" or
-- "argon".
function place.build(
	projectFile: string,
	builder: string,
	specs: string,
	runtime: string,
	replace: { [string]: string }?
): Built
	if not fs.isFile(projectFile) then
		error(`the project {projectFile} does not exist (set project in playthrough.toml)`, 0)
	end
	if not fs.isDir(place.WORK) then
		fs.writeDir(place.WORK)
	end
	local gameFile = paths.join(place.WORK, "game.rbxl")
	exec(builder, { "build", projectFile, "--output", gameFile })

	local game = roblox.deserializePlace(fs.readFile(gameFile))
	local instrumented = if replace then replaceSources(game, builder, projectFile, replace) else 0
	local made = place.harness(builder, specs, runtime)
	local replicated = game:GetService("ReplicatedStorage")
	local old = replicated:FindFirstChild("Playthrough")
	if old then
		old:Destroy()
	end
	made.folder.Parent = replicated
	made.server.Parent = game:GetService("ServerScriptService")
	made.client.Parent = child(game:GetService("StarterPlayer"), "StarterPlayerScripts", "StarterPlayerScripts")

	local output = paths.join(place.WORK, "test.rbxl")
	fs.writeFile(output, roblox.serializePlace(game))
	return { file = output, runtimeFrom = made.runtimeFrom, instrumented = instrumented }
end

return place
