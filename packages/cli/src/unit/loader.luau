--!strict
-- Loads a project's modules in Lune the way Roblox's require-by-string does, so unit specs can
-- require the game's pure modules by relative path:
--   "./Sibling", "../Up/Module"    from a module's folder (from an init's parent folder)
--   "@self/Child"                  from an init module's own folder
--   "@lune/..."                    Lune's own libraries
-- Every module is loaded once and shared, so a spec and the code under test see one copy.
--
-- The runtime is special: a Wally install puts a link file at `runtime`
-- (DevPackages/Playthrough.lua) that only works inside Roblox, so a require that lands on the
-- runtime's path loads the runtime from `runtimeFiles` instead (the copy built into the CLI).

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local paths = require("../util/paths")

local loader = {}

export type Options = {
	runtime: string, -- where specs require Playthrough from: "DevPackages/Playthrough"
	runtimeFiles: { [string]: string }?, -- the runtime's sources by path inside it; nil: read `runtime` from disk
	replace: { [string]: string }?, -- sources to load in place of files: coverage's instrumented copies
	globals: { [any]: any }?, -- the `_G` every module shares (one per loader by default)
}

export type Loader = {
	require: (path: string) -> any, -- loads a file by its path from the project root
}

local EXTENSIONS = { ".luau", ".lua" }

local function parent(path: string): string
	local segments = paths.segments(path)
	table.remove(segments)
	return table.concat(segments, "/")
end

-- Folds "." and ".." out of a relative path.
local function collapse(path: string): string
	local out = {}
	for _, segment in string.split(paths.normalize(path), "/") do
		if segment == ".." then
			assert(#out > 0 and out[#out] ~= "..", `{path} leaves the project folder`)
			table.remove(out)
		elseif segment ~= "." and segment ~= "" then
			table.insert(out, segment)
		end
	end
	return table.concat(out, "/")
end

local function isInit(file: string): boolean
	local name = paths.segments(file)
	local last = name[#name]
	return last == "init.luau" or last == "init.lua"
end

function loader.new(options: Options): Loader
	local runtimeRoot = collapse(options.runtime)
	local cache: { [string]: { value: any } } = {}
	local loading: { [string]: boolean } = {}
	local shared = options.globals or {}

	-- The source of a file, from the built-in runtime when it lies under the runtime's path.
	local function read(file: string): string?
		local files = options.runtimeFiles
		if files then
			if file == runtimeRoot .. ".luau" or file == runtimeRoot .. ".lua" then
				return nil -- the Wally link file; the runtime's init stands in for it
			end
			local prefix = runtimeRoot .. "/"
			if string.sub(file, 1, #prefix) == prefix then
				return files[string.sub(file, #prefix + 1)]
			end
		end
		return if fs.isFile(file) then fs.readFile(file) else nil
	end

	-- The file a module path names: the path with an extension, or its folder's init. Under the
	-- built-in runtime the link file reads as missing, so its init is found.
	local function find(modulePath: string): (string?, string?)
		for _, extension in EXTENSIONS do
			local source = read(modulePath .. extension)
			if source then
				return modulePath .. extension, source
			end
		end
		for _, extension in EXTENSIONS do
			local file = `{modulePath}/init{extension}`
			local source = read(file)
			if source then
				return file, source
			end
		end
		return nil, nil
	end

	local load: (file: string, source: string) -> any

	local function requireFrom(file: string): (path: string) -> any
		return function(path: string): any
			if string.sub(path, 1, 6) == "@lune/" then
				return require(path) :: any
			end
			local base
			if string.sub(path, 1, 6) == "@self/" then
				assert(isInit(file), `{file}: @self is for init modules; use ./ here`)
				base = parent(file)
				path = string.sub(path, 7)
			elseif string.sub(path, 1, 2) == "./" or string.sub(path, 1, 3) == "../" then
				-- An init module stands for its folder, so its siblings are the folder's.
				base = if isInit(file) then parent(parent(file)) else parent(file)
			else
				-- shortcut: only @lune and @self aliases; read .luaurc aliases when a project needs one.
				error(`{file}: cannot require {string.format("%q", path)}; use a relative path`, 2)
			end
			local modulePath = collapse(if base == "" then path else `{base}/{path}`)
			local target, source = find(modulePath)
			if not target or not source then
				error(`{file}: no module at {modulePath}`, 2)
			end
			return load(target, source)
		end
	end

	function load(file: string, source: string): any
		local cached = cache[file]
		if cached then
			return cached.value
		end
		source = if options.replace and options.replace[file] then options.replace[file] else source
		assert(not loading[file], `{file} requires itself through a cycle`)
		loading[file] = true
		-- "@" makes tracebacks show the path as it is, so a failure's line can be found.
		local chunk = luau.load(source, {
			debugName = `@{file}`,
			environment = { require = requireFrom(file), task = task, _G = shared },
		})
		local ok, value = pcall(chunk)
		loading[file] = nil
		if not ok then
			error(value, 0)
		end
		cache[file] = { value = value }
		return value
	end

	return {
		require = function(path: string): any
			local file = collapse(path)
			local source = read(file)
			if not source then
				error(`no file at {file}`, 2)
			end
			return load(file, source)
		end,
	}
end

return loader
