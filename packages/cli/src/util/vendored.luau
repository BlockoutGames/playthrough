--!strict
-- The runtime `playthrough init` writes into a project with no Wally install, at the `runtime`
-- path, so specs' requires resolve on disk and the editor (luau-lsp) has the runtime's types. A
-- README in it marks it as Playthrough's: runs use the copy built into the CLI, never this one,
-- and `init` rewrites it when it differs from the CLI's. Anything else at that path (Wally's
-- link file, a folder of the project's own) is the project's and is left alone.

local fs = require("@lune/fs")
local paths = require("./paths")

local vendored = {}

local README = "README.md"
local HEADING = "# Playthrough runtime, written by `playthrough init`"

-- Writes `files` (the runtime's sources by path inside it) into `folder`, emptied first.
function vendored.copy(folder: string, files: { [string]: string })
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
end

-- Whether the folder at `runtime` is a copy `init` wrote.
function vendored.is(runtime: string): boolean
	local file = paths.join(runtime, README)
	return fs.isFile(file) and string.sub(fs.readFile(file), 1, #HEADING) == HEADING
end

-- Whether the copy at `runtime` holds exactly `files`.
function vendored.matches(runtime: string, files: { [string]: string }): boolean
	for name, source in files do
		local file = paths.join(runtime, name)
		if not fs.isFile(file) or fs.readFile(file) ~= source then
			return false
		end
	end
	return true
end

function vendored.write(runtime: string, files: { [string]: string }, version: string)
	vendored.copy(runtime, files)
	fs.writeFile(
		paths.join(runtime, README),
		`{HEADING}\n\nThe runtime of playthrough {version}, here so specs' requires resolve and your editor has its types.\n`
			.. "`playthrough test` and `playthrough run` use the copy built into the CLI, not this one.\n"
			.. "After updating the CLI, run `playthrough init` again to update this copy. Don't edit it.\n"
			.. "With the Wally package (blockoutgames/playthrough) installed here instead, delete this folder.\n"
	)
end

return vendored
