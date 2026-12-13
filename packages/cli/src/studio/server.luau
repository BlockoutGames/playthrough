--!strict
-- What `playthrough serve` answers the Studio plugin, over HTTP on localhost:
--   GET  /api/info      the version and the project
--   GET  /api/specs     the end-to-end spec files: { file, path }
--   GET  /api/harness   what to put in the open place for a run, built from the files on disk
--                       now: { folder, server, client }, each { className, name, source?, children }
--   POST /api/results   one spec file's result, printed in the terminal like `playthrough run`
-- The handler is a plain function of the request, so specs call it without a socket.

local serde = require("@lune/serde")
local config = require("../project/config")
local discover = require("../project/discover")
local place = require("../project/place")

local server = {}

server.PORT = 34873 -- beside Rojo's 34872

export type Request = { method: string, path: string, body: string? }
export type Response = { status: number, headers: { [string]: string }, body: string }

export type Node = { className: string, name: string, source: string?, children: { Node } }

-- An instance as the plugin rebuilds it: class, name, source and children (no other properties).
function server.encode(instance: any): Node
	local children = {}
	for _, child in instance:GetChildren() do
		table.insert(children, server.encode(child))
	end
	return {
		className = instance.ClassName,
		name = instance.Name,
		source = if instance:IsA("LuaSourceContainer") then instance.Source else nil,
		children = children,
	}
end

local function json(status: number, value: any): Response
	return {
		status = status,
		headers = { ["Content-Type"] = "application/json" },
		body = serde.encode("json", value),
	}
end

export type Hooks = {
	version: string,
	onResult: (result: any) -> (), -- a spec file's result from the plugin
}

function server.handler(settings: config.Config, hooks: Hooks): (request: Request) -> Response
	return function(request: Request): Response
		local ok, response = pcall(function(): Response
			local route = `{request.method} {request.path}`
			if route == "GET /api/info" then
				return json(200, { name = "playthrough", version = hooks.version, project = settings.project })
			elseif route == "GET /api/specs" then
				return json(200, discover.specs(settings.specs))
			elseif route == "GET /api/harness" then
				local made = place.harness(settings.builder, settings.specs, settings.runtime)
				return json(200, {
					folder = server.encode(made.folder),
					server = server.encode(made.server),
					client = server.encode(made.client),
				})
			elseif route == "POST /api/results" then
				local result = serde.decode("json", request.body or "")
				if type(result) ~= "table" or type(result.file) ~= "string" or type(result.tests) ~= "table" then
					return json(400, { error = "expected a spec file's result" })
				end
				hooks.onResult(result)
				return json(200, { ok = true })
			end
			return json(404, { error = `no route {route}` })
		end)
		return if ok then response else json(500, { error = tostring(response) })
	end
end

return server
