--!strict
-- Watch mode for `playthrough serve`: notices when a file under the watched folders is saved,
-- added or removed (by its modification time, checked once a second), and numbers each change, so
-- the plugin can ask "what changed since version n?" and rerun what it touched.

local fs = require("@lune/fs")
local task = require("@lune/task")
local paths = require("../util/paths")

local watch = {}

watch.KEEP = 500 -- changes remembered, for a plugin that asks after a long gap

export type Watcher = {
	scan: () -> { string }, -- checks the files now; returns the ones that changed
	changes: (since: number, wait: number?) -> { version: number, files: { string } },
	version: () -> number,
}

-- Every file under `roots`, with its modification time in milliseconds.
function watch.snapshot(roots: { string }): { [string]: number }
	local found: { [string]: number } = {}
	local function visit(path: string)
		if fs.isDir(path) then
			for _, name in fs.readDir(path) do
				-- Tool folders hold nothing a test depends on, and can hold a great many files.
				if name ~= ".git" and name ~= "node_modules" and name ~= ".playthrough" then
					visit(paths.join(path, name))
				end
			end
		elseif fs.isFile(path) then
			local ok, metadata = pcall(fs.metadata, path)
			local modified = if ok then metadata.modifiedAt else nil
			found[paths.normalize(path)] = if modified then modified.unixTimestampMillis else 0
		end
	end
	for _, root in roots do
		visit(root)
	end
	return found
end

-- The files that differ between two snapshots: changed, added or gone.
function watch.diff(before: { [string]: number }, after: { [string]: number }): { string }
	local changed = {}
	for file, time in after do
		if before[file] ~= time then
			table.insert(changed, file)
		end
	end
	for file in before do
		if after[file] == nil then
			table.insert(changed, file)
		end
	end
	table.sort(changed)
	return changed
end

function watch.new(roots: { string }): Watcher
	local current = watch.snapshot(roots)
	local version = 0
	local log: { { version: number, file: string } } = {}

	local self: Watcher
	self = {
		scan = function(): { string }
			local now = watch.snapshot(roots)
			local changed = watch.diff(current, now)
			current = now
			if #changed > 0 then
				version += 1
				for _, file in changed do
					table.insert(log, { version = version, file = file })
				end
				while #log > watch.KEEP do
					table.remove(log, 1)
				end
			end
			return changed
		end,
		-- Waits up to `wait` seconds for a change after `since`. A `since` from before a restart
		-- (higher than any version here) gets the current version, so the plugin starts over.
		changes = function(since: number, wait: number?)
			local deadline = os.clock() + (wait or 15)
			while version == since and os.clock() < deadline do
				task.wait(0.25)
			end
			local files: { string } = {}
			local seen: { [string]: boolean } = {}
			if since <= version then
				for _, entry in log do
					if entry.version > since and not seen[entry.file] then
						seen[entry.file] = true
						table.insert(files, entry.file)
					end
				end
			end
			return { version = version, files = files }
		end,
		version = function(): number
			return version
		end,
	}
	return self
end

return watch
