--!strict
-- playthrough hooks install | uninstall: Playthrough's git hooks (pre-commit runs the unit specs
-- that changed, pre-push runs them all) in the repository's hooks folder. Each hook it writes has
-- a `# playthrough-hook` line, so it never overwrites or removes a hook someone else wrote.

local fs = require("@lune/fs")
local process = require("@lune/process")
local args = require("../util/args")
local embedded = require("../embedded")
local paths = require("../util/paths")

local MARKER = "# playthrough-hook"
local SOURCE = "packages/git/hooks" -- read from here when running from the repository's source

local hooks = {}

-- The hook scripts by name: built into the executable, or read from the repository in development.
function hooks.scripts(): { [string]: string }
	if embedded.hooks then
		return embedded.hooks
	end
	local found = {}
	if fs.isDir(SOURCE) then
		for _, name in fs.readDir(SOURCE) do
			found[name] = fs.readFile(paths.join(SOURCE, name))
		end
	end
	return found
end

-- The repository's hooks folder (core.hooksPath and worktrees included), from git.
function hooks.folder(): string
	local result = process.exec("git", { "rev-parse", "--git-path", "hooks" })
	if not result.ok then
		error("hooks install works in a git repository: git rev-parse found none here", 0)
	end
	return paths.normalize((string.gsub(result.stdout, "%s+$", "")))
end

-- Writes `scripts` into `folder`. Returns a line per hook saying what happened.
function hooks.install(folder: string, scripts: { [string]: string }): { string }
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
	local lines = {}
	local names = {}
	for name in scripts do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local target = paths.join(folder, name)
		if fs.isFile(target) and not string.find(fs.readFile(target), MARKER, 1, true) then
			table.insert(
				lines,
				`  {name}: left as it is: someone else wrote it, so call playthrough test from it yourself`
			)
		else
			fs.writeFile(target, scripts[name])
			if process.os ~= "windows" then
				process.exec("chmod", { "+x", target })
			end
			table.insert(lines, `  {name}: installed`)
		end
	end
	return lines
end

-- Removes the hooks Playthrough wrote from `folder`.
function hooks.uninstall(folder: string, scripts: { [string]: string }): { string }
	local lines = {}
	for name in scripts do
		local target = paths.join(folder, name)
		if fs.isFile(target) and string.find(fs.readFile(target), MARKER, 1, true) then
			fs.removeFile(target)
			table.insert(lines, `  {name}: removed`)
		end
	end
	table.sort(lines)
	return lines
end

return {
	name = "hooks",
	usage = "hooks install|uninstall",
	summary = "Add git hooks: unit specs that changed before a commit, all of them before a push",
	options = {},
	run = function(parsed: args.Parsed): number
		local action = parsed.positional[1]
		local scripts = hooks.scripts()
		if next(scripts) == nil then
			error("this playthrough has no git hooks built in; build it with lune run bundle", 0)
		end
		local lines
		if action == "install" then
			lines = hooks.install(hooks.folder(), scripts)
			table.insert(lines, "Skip them once with PLAYTHROUGH_SKIP_HOOKS=1, or git commit --no-verify.")
		elseif action == "uninstall" then
			lines = hooks.uninstall(hooks.folder(), scripts)
			if #lines == 0 then
				table.insert(lines, "  no Playthrough hooks to remove")
			end
		else
			error("hooks takes install or uninstall", 0)
		end
		print(table.concat(lines, "\n"))
		return 0
	end,
	install = hooks.install,
	uninstall = hooks.uninstall,
	scripts = hooks.scripts,
}
