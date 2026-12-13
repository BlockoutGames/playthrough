--!strict
-- playthrough show-report [folder]: opens the HTML report in the default browser. The page is
-- self-contained, so it opens straight from disk with no server.

local fs = require("@lune/fs")
local process = require("@lune/process")
local args = require("../util/args")
local config = require("../project/config")
local paths = require("../util/paths")

-- The program and arguments that open a file with the system's default app.
local function opener(file: string): (string, { string })
	if process.os == "windows" then
		-- Unlike `start`, this takes the path as one argument, spaces and all.
		return "rundll32", { "url.dll,FileProtocolHandler", file }
	elseif process.os == "macos" then
		return "open", { file }
	end
	return "xdg-open", { file }
end

return {
	name = "show-report",
	usage = "show-report [folder]",
	summary = "Open the HTML report of the last runs in the browser",
	options = { "config" },
	run = function(parsed: args.Parsed): number
		local folder = parsed.positional[1] or config.load(args.text(parsed, "config")).report
		local index = paths.join(folder, "index.html")
		if not fs.isFile(index) then
			error(`there is no report at {index}: run playthrough run or playthrough test first`, 0)
		end
		local file = paths.native(index)
		local program, arguments = opener(file)
		local ok = pcall(process.exec, program, arguments)
		if not ok then
			print(`Could not open a browser; open {file} yourself.`)
			return 0
		end
		print(`Opened {file}`)
		return 0
	end,
}
