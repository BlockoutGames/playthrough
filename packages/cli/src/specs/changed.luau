--!strict
-- --only-changed: the spec files a change touches, from git. A spec file runs when it changed
-- itself, when one of its require calls names a module that changed
-- (`require(script.Parent.Shop)`, `require("../src/Shop")` both name Shop), or when it holds the
-- changed file's path (`load("src/server/Shop.luau")`, for specs that load sources themselves).
--
-- shortcut: only modules a spec names directly count, not modules those modules require; follow
-- requires through the sourcemap if specs that test through layers are missed.

local fs = require("@lune/fs")
local process = require("@lune/process")
local discover = require("./discover")
local paths = require("../util/paths")

local changed = {}

local function git(arguments: { string }): { string }
	local result = process.exec("git", arguments)
	if not result.ok then
		error(`--only-changed needs git: git {table.concat(arguments, " ")} failed: {result.stderr}`, 0)
	end
	local lines = {}
	for line in string.gmatch(result.stdout, "[^\r\n]+") do
		table.insert(lines, paths.normalize(line))
	end
	return lines
end

-- The files changed since `ref` (HEAD when nil): staged, unstaged and untracked, relative to the
-- current folder. For another ref, since where this branch left it (git merge-base).
function changed.files(ref: string?): { string }
	local base = "HEAD"
	if ref and ref ~= "HEAD" then
		base = git({ "merge-base", ref, "HEAD" })[1] or error(`--only-changed: no common commit with {ref}`, 0)
	end
	local files = git({ "diff", "--name-only", "--relative", base, "--" })
	for _, file in git({ "ls-files", "--others", "--exclude-standard" }) do
		table.insert(files, file)
	end
	return files
end

-- The name a module is required by: the file name without .luau, .server, .client; a folder's
-- init file goes by the folder's name.
function changed.moduleName(file: string): string?
	local name = string.match(file, "([^/]+)%.luau?$")
	if not name then
		return nil
	end
	name = (string.gsub((string.gsub(name, "%.server$", "")), "%.client$", ""))
	if name == "init" then
		return string.match(file, "([^/]+)/[^/]+$")
	end
	return name
end

-- Whether one of `text`'s require calls names `name`: require(script.Parent.Shop),
-- require("../src/Shop"), require(Shared:WaitForChild("Shop")).
function changed.names(text: string, name: string): boolean
	local escaped = string.gsub(name, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	for call in string.gmatch(text, "require%s*(%b())") do
		if string.find(call, "%f[%w_]" .. escaped .. "%f[^%w_]") then
			return true
		end
	end
	return false
end

-- Of `specs`, those that `files` (changed files, relative to the project) touch.
function changed.select(specs: { discover.SpecFile }, files: { string }): { discover.SpecFile }
	local set: { [string]: boolean } = {}
	local modules: { string } = {}
	local sources: { string } = {}
	for _, file in files do
		set[file] = true
		if string.match(file, "%.luau?$") and not discover.isSpec(file) then
			table.insert(sources, file)
		end
		local name = changed.moduleName(file)
		if name and not discover.isSpec(file, "e2e") and not discover.isSpec(file, "unit") then
			table.insert(modules, name)
		end
	end
	local kept = {}
	for _, spec in specs do
		local keep = set[spec.file] == true
		if not keep and #modules + #sources > 0 then
			local ok, text = pcall(fs.readFile, spec.file)
			if ok then
				for _, name in modules do
					if changed.names(text, name) then
						keep = true
						break
					end
				end
				for _, source in sources do
					keep = keep or string.find(text, source, 1, true) ~= nil
				end
			end
		end
		if keep then
			table.insert(kept, spec)
		end
	end
	return kept
end

-- Applies --only-changed (true, or a ref) to `specs`. Returns the specs left, and a line to print
-- when none are.
function changed.apply(specs: { discover.SpecFile }, flag: (string | boolean)?): ({ discover.SpecFile }, string?)
	if not flag then
		return specs, nil
	end
	local ref = if type(flag) == "string" then flag else nil
	local kept = changed.select(specs, changed.files(ref))
	if #kept == 0 then
		return kept, `No spec file changed since {ref or "HEAD"}, or names a changed module: nothing to run.`
	end
	return kept, nil
end

return changed
