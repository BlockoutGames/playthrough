--!strict
-- Path helpers. Inside the CLI every path uses forward slashes; `native` converts one for a
-- program that wants the platform's own form (Roblox Studio on Windows).

local process = require("@lune/process")

local paths = {}

function paths.normalize(path: string): string
	local forward = string.gsub(path, "\\", "/")
	local collapsed = string.gsub(forward, "//+", "/")
	if #collapsed > 1 then
		collapsed = string.gsub(collapsed, "/$", "")
	end
	return collapsed
end

function paths.join(...: string): string
	return paths.normalize(table.concat({ ... }, "/"))
end

function paths.isAbsolute(path: string): boolean
	return string.match(path, "^%a:[/\\]") ~= nil or string.sub(path, 1, 1) == "/"
end

function paths.absolute(path: string): string
	if paths.isAbsolute(path) then
		return paths.normalize(path)
	end
	return paths.join(process.cwd, path)
end

function paths.native(path: string): string
	local absolute = paths.absolute(path)
	if process.os == "windows" then
		return (string.gsub(absolute, "/", "\\"))
	end
	return absolute
end

-- The folders of a relative path: "tests/e2e" -> { "tests", "e2e" }.
function paths.segments(path: string): { string }
	local list = {}
	for part in string.gmatch(paths.normalize(path), "[^/]+") do
		if part ~= "." then
			table.insert(list, part)
		end
	end
	return list
end

-- The name Rojo gives a file's instance: the file name without .luau / .lua.
function paths.instanceName(fileName: string): string
	return (string.gsub(fileName, "%.luau?$", ""))
end

return paths
