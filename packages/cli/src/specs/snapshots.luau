--!strict
-- Snapshot files: a spec's snapshots in __snapshots__/<spec name>.snap.luau beside it, a module
-- that returns a table of key -> the value's text (Shared/Assertions/Snapshots.luau makes both). The
-- command reads a spec's table here and hands it to the runner (in Lune, or in Studio through the
-- boot request); the runner returns what the file should hold, and `save` writes it back.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local Protocol = require("../../../runtime/src/Shared/Protocol")
local paths = require("../util/paths")

local snapshots = {}

export type Saved = { [string]: string }
export type Totals = { written: number, updated: number, obsolete: number }

-- "tests/Shop.spec.luau" -> "tests/__snapshots__/Shop.spec.snap.luau"
function snapshots.path(spec: string): string
	local folder, name = string.match(paths.normalize(spec), "^(.-)([^/]+)$")
	return `{folder}__snapshots__/{string.gsub(name :: string, "%.luau?$", "")}.snap.luau`
end

-- Whether snapshots that are missing fail instead of being written: CI says so, as for Jest.
function snapshots.ci(): boolean
	local value = process.env.CI
	return value ~= nil and value ~= "" and value ~= "false" and value ~= "0"
end

-- A spec's saved snapshots (empty when it has none), or why its file cannot be read.
function snapshots.read(spec: string): (Saved?, string?)
	local file = snapshots.path(spec)
	if not fs.isFile(file) then
		return {}, nil
	end
	local ok, saved = pcall(function()
		return luau.load(fs.readFile(file), { debugName = file, environment = {} })()
	end)
	if not ok or type(saved) ~= "table" then
		return nil, `{file} is not a snapshot file: {if ok then "it does not return a table" else saved}`
	end
	return saved, nil
end

-- A long string that holds `text` exactly: its level is one no "]==]" in the text closes.
local function long(text: string): string
	local level = ""
	while string.find(text .. "]", `]{level}]`, 1, true) do
		level ..= "="
	end
	-- A newline straight after the opening bracket is dropped when the string is read.
	return `[{level}[\n{text}]{level}]`
end

function snapshots.encode(saved: Saved): string
	local keys = {}
	for key in saved do
		table.insert(keys, key)
	end
	table.sort(keys)
	local lines = {
		"-- Written by Playthrough: each snapshot by its test's name. Review changes as you would code;",
		"-- playthrough test --update-snapshots rewrites them.",
		"return {",
	}
	for _, key in keys do
		table.insert(lines, `\t[{string.format("%q", key)}] = {long(saved[key])},`)
	end
	table.insert(lines, "}")
	return table.concat(lines, "\n") .. "\n"
end

-- Whether a snapshot key is one of a test that did not run to its end here (skipped, filtered
-- out or failed): its snapshots are kept, not obsolete.
local function keptFor(key: string, tests: { Protocol.TestResult }): boolean
	for _, test in tests do
		if test.status ~= "passed" then
			local rest = string.sub(key, #test.name + 1)
			if
				string.sub(key, 1, #test.name) == test.name
				and (string.match(rest, "^ %d+$") or string.sub(rest, 1, 2) == ": ")
			then
				return true
			end
		end
	end
	return false
end

-- Writes each spec's snapshot file when a snapshot is new or changed (or, with `update`, one is
-- obsolete), and takes the snapshots out of the results, which go on to the reports.
function snapshots.save(results: { Protocol.FileResult }, update: boolean): Totals
	local totals: Totals = { written = 0, updated = 0, obsolete = 0 }
	for _, result in results do
		local checked = result.snapshots
		result.snapshots = nil
		local saved = if checked and not result.error then snapshots.read(result.file) else nil
		if not checked or not saved then
			continue
		end
		local kept: Saved = table.clone(checked)
		local changed = false
		for key, text in checked do
			if saved[key] == nil then
				totals.written += 1
			elseif saved[key] ~= text then
				totals.updated += 1
			end
			changed = changed or saved[key] ~= text
		end
		for key, text in saved do
			if checked[key] == nil and not keptFor(key, result.tests) then
				totals.obsolete += 1
				changed = changed or update
				if update then
					continue
				end
			end
			kept[key] = kept[key] or text
		end
		local file = snapshots.path(result.file)
		if changed and next(kept) == nil then
			fs.removeFile(file)
		elseif changed then
			local folder = string.match(file, "^(.*)/[^/]*$")
			if folder and not fs.isDir(folder) then
				fs.writeDir(folder)
			end
			fs.writeFile(file, snapshots.encode(kept))
		end
	end
	return totals
end

-- "  3 snapshots written, 1 updated", or nil when nothing changed.
function snapshots.summary(totals: Totals, update: boolean): string?
	local parts = {}
	local function add(count: number, what: string)
		if count > 0 then
			local noun = if #parts > 0 then "" elseif count == 1 then " snapshot" else " snapshots"
			table.insert(parts, `{count}{noun} {what}`)
		end
	end
	add(totals.written, "written")
	add(totals.updated, "updated")
	add(totals.obsolete, if update then "removed" else "obsolete (--update-snapshots removes them)")
	return if #parts > 0 then "  " .. table.concat(parts, ", ") else nil
end

return snapshots
