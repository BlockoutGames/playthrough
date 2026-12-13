--!strict
-- What `playthrough serve` answers the Studio plugin, over HTTP on localhost:
--   GET  /api/info              the version, the project and the report folder
--   GET  /api/specs             the end-to-end spec files: { file, path }
--   GET  /api/harness           what to put in the open place for a run, built from the files on
--                               disk now: { folder, server, client }, each { className, name,
--                               source?, children }
--   GET  /api/changes?since=n   waits (up to a few seconds) for a file to change after version n:
--                               { version, files }, for watch mode
--   GET  /api/coverage          the last run's coverage, each file with its place in the game
--   POST /api/results           one spec file's result, printed in the terminal like `playthrough run`
--   POST /api/finish            the end of a run: writes the HTML report of its results
--   POST /api/open              { file, line? }: opens a project file at a line in the editor
--   POST /api/show-report       opens the HTML report in the browser
--   POST /api/save-spec         { source, name? }: saves a recording as a new spec in the e2e
--                               folder, never over a file: { file }
-- A POST must carry the X-Playthrough header: a web page cannot send it to localhost without a
-- CORS preflight, which serve never answers, so no page in a browser can drive serve.
-- The handler is a plain function of the request, so specs call it without a socket.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local common = require("../levels/common")
local config = require("../config/config")
local paths = require("../util/paths")
local place = require("./place")
local specs = require("../survey/specs")

local server = {}

server.PORT = 34873 -- beside Rojo's 34872
server.HEADER = "x-playthrough"

export type Request = {
	method: string,
	path: string,
	body: string?,
	query: { [string]: string? }?,
	headers: { [string]: string }?,
}
export type Response = { status: number, headers: { [string]: string }, body: string }

export type Node = { className: string, name: string, source: string?, children: { Node } }

export type Changes = { version: number, files: { string } }

export type CoverageFile = {
	file: string,
	instance: { string }?, -- the names from the DataModel down, when the sourcemap places it
	percent: number,
	covered: number,
	total: number,
	missed: { number },
}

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

-- A path the editor may open: relative, inside the project, and plain, so it never needs quoting.
function server.safePath(file: any): boolean
	return type(file) == "string"
		and file ~= ""
		and string.match(file, "^[%w_%-%./ ]+$") ~= nil
		and string.sub(file, 1, 1) ~= "/"
		and string.find(file, "..", 1, true) == nil
end

server.MAX_SPEC = 200000 -- bytes of a recording save-spec takes

-- Saves `source` (a recording from the plugin) as a new spec in the e2e folder, named from `name`
-- ("a shop visit" is AShopVisit.e2e.luau), the next free name when one is taken; never over a
-- file. Its require of the runtime is set for where it lands. Returns the file, from the project.
function server.saveSpec(settings: config.Config, source: string, name: string?): string
	local stem = string.gsub(name or "", "%w+", function(word: string)
		return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
	end)
	stem = string.sub((string.gsub(stem, "[^%w]", "")), 1, 60)
	stem = if stem == "" or string.match(stem, "^%d") then "Recorded" .. stem else stem
	local folder = specs.folder(settings.run.specs, "tests/e2e")
	for count = 1, 99 do
		local file = paths.join(folder, `{stem}{if count > 1 then count else ""}.e2e.luau`)
		-- The folder comes from the config; a file outside the project is never written.
		if not server.safePath(file) then
			error(`the e2e folder {folder} is not a plain path inside the project`, 0)
		end
		if not fs.isFile(file) and not fs.isDir(file) then
			if not fs.isDir(folder) then
				fs.writeDir(folder)
			end
			local line = specs.requireRuntime(file, settings.runtime)
			local fixed = string.gsub(source, "local Playthrough = require%b()", function()
				return line
			end, 1)
			fs.writeFile(file, fixed)
			return file
		end
	end
	error(`{folder} already has {stem}.e2e.luau to {stem}99.e2e.luau; give the recording another name`, 0)
end

export type Hooks = {
	version: string,
	onResult: (result: any) -> (), -- a spec file's result from the plugin
	onFinish: ((seconds: number) -> string?)?, -- the run is over; returns the report's path
	changes: ((since: number) -> Changes)?, -- yields until something changes, or a few seconds pass
	open: ((file: string, line: number?) -> (boolean, string?))?,
	coverage: (() -> any)?,
	showReport: (() -> (boolean, string?))?,
}

local function decodeBody(request: Request): any
	local ok, value = pcall(serde.decode, "json" :: "json", request.body or "")
	return if ok then value else nil
end

function server.handler(settings: config.Config, hooks: Hooks): (request: Request) -> Response
	return function(request: Request): Response
		local ok, response = pcall(function(): Response
			local route = `{request.method} {request.path}`
			if request.method == "POST" then
				local headers = request.headers or {}
				if headers[server.HEADER] == nil then
					return json(403, { error = `a POST needs the {server.HEADER} header` })
				end
			end
			if route == "GET /api/info" then
				return json(200, {
					name = "playthrough",
					version = hooks.version,
					project = settings.project,
					report = settings.report.folder,
				})
			elseif route == "GET /api/specs" then
				return json(200, common.specs(settings, common.E2E))
			elseif route == "GET /api/harness" then
				local made =
					place.harness(settings.builder, place.mounts(common.specs(settings, common.E2E)), settings.runtime)
				return json(200, {
					folder = server.encode(made.folder),
					server = server.encode(made.server),
					client = server.encode(made.client),
				})
			elseif route == "GET /api/changes" then
				if not hooks.changes then
					return json(404, { error = "this serve does not watch files" })
				end
				local query: { [string]: string? } = request.query or {}
				local since = tonumber(query.since) or 0
				return json(200, hooks.changes(since))
			elseif route == "GET /api/coverage" then
				local found = if hooks.coverage then hooks.coverage() else nil
				return json(200, found or { files = {} })
			elseif route == "POST /api/results" then
				local result = decodeBody(request)
				if type(result) ~= "table" or type(result.file) ~= "string" or type(result.tests) ~= "table" then
					return json(400, { error = "expected a spec file's result" })
				end
				hooks.onResult(result)
				return json(200, { ok = true })
			elseif route == "POST /api/finish" then
				local body = decodeBody(request)
				local seconds = if type(body) == "table" and type(body.seconds) == "number" then body.seconds else 0
				local report = if hooks.onFinish then hooks.onFinish(seconds) else nil
				return json(200, { ok = true, report = report })
			elseif route == "POST /api/open" then
				local body = decodeBody(request)
				local file = if type(body) == "table" then body.file else nil
				local line = if type(body) == "table" and type(body.line) == "number" then body.line else nil
				if not server.safePath(file) then
					return json(400, { error = "expected a project file to open" })
				end
				if not hooks.open then
					return json(404, { error = "this serve cannot open files" })
				end
				local opened, problem = hooks.open(file, line)
				return if opened
					then json(200, { ok = true })
					else json(500, { error = problem or "could not open it" })
			elseif route == "POST /api/save-spec" then
				local body = decodeBody(request)
				local source = if type(body) == "table" then body.source else nil
				local name = if type(body) == "table" and type(body.name) == "string" then body.name else nil
				if type(source) ~= "string" or source == "" or #source > server.MAX_SPEC then
					return json(400, { error = "expected a recording's source" })
				end
				return json(200, { file = server.saveSpec(settings, source, name) })
			elseif route == "POST /api/show-report" then
				if not hooks.showReport then
					return json(404, { error = "this serve cannot open the report" })
				end
				local opened, problem = hooks.showReport()
				return if opened
					then json(200, { ok = true })
					else json(500, { error = problem or "could not open it" })
			end
			return json(404, { error = `no route {route}` })
		end)
		return if ok then response else json(500, { error = tostring(response) })
	end
end

return server
