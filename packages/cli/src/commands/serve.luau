--!strict
-- playthrough serve: lets the Playthrough plugin in an open Studio run the spec files of this
-- project there, against the game as it is open (synced by Rojo), and prints each result here as
-- `playthrough run` does. Listens on localhost only. Runs until stopped with Ctrl+C.

local net = require("@lune/net")
local task = require("@lune/task")
local args = require("../util/args")
local config = require("../project/config")
local embedded = require("../embedded")
local server = require("../studio/server")
local terminal = require("../report/terminal")

return {
	name = "serve",
	usage = "serve",
	summary = "Let the Studio plugin run the specs in an open Studio",
	options = { "config", "port" },
	run = function(parsed: args.Parsed): number
		local settings = config.load(args.text(parsed, "config"))
		local port = args.integer(parsed, "port", server.PORT, 1024, 65535)
		local handle = server.handler(settings, {
			version = embedded.version or "dev",
			onResult = function(result)
				print(terminal.fileLine(result))
				print(terminal.summary({ result }, result.seconds or 0))
			end,
		})
		net.serve(port, {
			address = "http://127.0.0.1",
			handleRequest = function(request)
				return handle({ method = request.method, path = request.path, body = request.body })
			end,
		})
		print(`playthrough serve: listening on localhost:{port} for the Studio plugin (Ctrl+C to stop)`)
		print(`specs: {settings.specs}  project: {settings.project}`)
		-- main exits when a command returns, so serve waits until it is stopped.
		while true do
			task.wait(3600)
		end
	end,
}
