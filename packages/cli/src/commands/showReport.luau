--!strict
-- playthrough show-report [folder]: opens the HTML report in the default browser. The page is
-- self-contained, so it opens straight from disk with no server.

local fs = require("@lune/fs")
local args = require("../util/args")
local config = require("../project/config")
local opener = require("../util/opener")
local paths = require("../util/paths")

return {
	name = "show-report",
	usage = "show-report [folder]",
	summary = "Open the HTML report of the last runs in the browser",
	options = { "config" },
	run = function(parsed: args.Parsed): number
		local folder = parsed.positional[1] or config.load(args.text(parsed, "config")).report.folder
		local index = paths.join(folder, "index.html")
		if not fs.isFile(index) then
			error(`there is no report at {index}: run playthrough run or playthrough test first`, 0)
		end
		local file = paths.native(index)
		if opener.file(file) then
			print(`Opened {file}`)
		else
			print(`Could not open a browser; open {file} yourself.`)
		end
		return 0
	end,
}
