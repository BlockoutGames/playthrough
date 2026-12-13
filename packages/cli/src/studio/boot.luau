--!strict
-- The script Studio runs from the command line (`--task RunScript`). It is a plugin-level
-- script in the edit DataModel: it reads the spec's options, starts a multiplayer test with
-- that many clients, and prints the result in numbered chunks the CLI picks out of Studio's log.
--
-- boot.script runs one spec file and quits. boot.loop keeps Studio open: it asks the CLI over
-- localhost HTTP for one spec file after another (studio/host.luau), each in its own fresh
-- test session, and posts each result back.

local serde = require("@lune/serde")
local Protocol = require("../../../runtime/src/Shared/Protocol")

local boot = {}

-- A boot script line printing a timing mark (Protocol.mark, which the boot script cannot require).
local function mark(name: string): string
	return `mark("{name}")`
end

-- The boot scripts' `mark(name)`: prints the mark for the log and keeps it in `marks`.
local MARK_FUNCTION = table.concat({
	"local marks = {}",
	"local function mark(name)",
	"	local now = DateTime.now().UnixTimestampMillis",
	"	marks[name] = marks[name] or now",
	`	print({string.format("%q", Protocol.TIMING_MARKER)} .. name .. " " .. now)`,
	"end",
}, "\n")

boot.MARKER = Protocol.RESULT_MARKER
-- Printed around a run with network conditions: the values before, and that they are back.
boot.NETWORK_BEFORE = "PLAYTHROUGH_NETWORK_BEFORE "
boot.NETWORK_RESTORED = "PLAYTHROUGH_NETWORK_RESTORED"
-- Printed when a run put back the values an earlier, stopped run left applied.
boot.NETWORK_RESET = "PLAYTHROUGH_NETWORK_RESET"
-- Studio cuts log lines at 1022 characters, its own prefix included.
boot.CHUNK = Protocol.RESULT_CHUNK

export type Request = {
	file: string,
	path: { string },
	grep: string?,
	grepInvert: string?,
	names: { string }?, -- the only tests to run (--test, --last-failed)
	coverage: boolean?,
	trace: boolean?,
	-- Network values an earlier, stopped run left applied: put back before anything else.
	restoreNetwork: { [string]: number }?,
	-- The spec's saved snapshots, for the runner to compare with; the result says what to write.
	snapshots: { saved: { [string]: string }, update: boolean?, ci: boolean? }?,
	survey: boolean?, -- playthrough survey: no spec; the result carries what the game has
}

-- The boot scripts' `runOne(request, fresh)`: one spec file's test session, from the edit
-- DataModel; returns its result, or a result with `error` when the session never gave one.
-- `fresh` is true for the first session since Studio opened the place.
local RUN_ONE = table.concat({
	"local function runOne(request, fresh)",
	"	local reset = false",
	"	if request.restoreNetwork then",
	"		local net = settings().Network",
	"		for key, value in request.restoreNetwork do",
	"			net[key] = value",
	"		end",
	"		reset = true",
	`		print({string.format("%q", boot.NETWORK_RESET)})`,
	"	end",
	"	local function fail(message)",
	"		return { file = request.file, tests = {}, logs = {}, seconds = 0, error = message, networkReset = reset }",
	"	end",
	-- A survey (playthrough survey) has no spec module: one player, and the harness looks around.
	"	local spec = { options = { clients = 1 } }",
	"	if not request.survey then",
	'		local node = ReplicatedStorage:FindFirstChild("Playthrough")',
	'		node = node and node:FindFirstChild("Root")',
	"		for _, name in request.path do",
	"			node = node and node:FindFirstChild(name)",
	"		end",
	"		if not node then",
	'			return fail("the spec module is missing from the test place")',
	"		end",
	"		local loaded, value = pcall(require, node)",
	'		if not loaded or type(value) ~= "table" or value.kind ~= "PlaythroughSpec" then',
	'			return fail(if loaded then "the spec module does not return Playthrough.spec(...)" else "the spec failed to load: " .. tostring(value))',
	"		end",
	"		spec = value",
	"	end",
	"	local clients = spec.options.clients or 1",
	-- Studio keeps these settings across restarts: note the values before, put them back after.
	"	local networkBefore = nil",
	"	if spec.network then",
	"		local net = settings().Network",
	"		networkBefore = {}",
	"		for key, value in spec.network do",
	"			networkBefore[key] = net[key]",
	"			net[key] = value",
	"		end",
	`		print({string.format("%q", boot.NETWORK_BEFORE)} .. HttpService:JSONEncode(networkBefore))`,
	"	end",
	"	local function restoreNetwork()",
	"		if networkBefore then",
	"			local net = settings().Network",
	"			for key, value in networkBefore do",
	"				net[key] = value",
	"			end",
	`			print({string.format("%q", boot.NETWORK_RESTORED)})`,
	"		end",
	"	end",
	"	local args = { playthrough = true, spec = request.path, file = request.file, grep = request.grep, grepInvert = request.grepInvert, names = request.names, coverage = request.coverage, trace = request.trace, snapshots = request.snapshots, dataStores = spec.options.dataStores, survey = request.survey }",
	"	local function start()",
	"		return pcall(function()",
	-- No players: a Run session, the server alone, with no client windows to open.
	"			if clients == 0 then",
	"				return StudioTestService:ExecuteRunModeAsync(args)",
	"			end",
	"			return StudioTestService:ExecuteMultiplayerTestAsync(clients, args)",
	"		end)",
	"	end",
	-- A Run session asked for before Studio's place is idle starts without its arguments and
	-- never ends. Nothing tells a script when the place has just loaded and is idle:
	-- StudioTestService.EditModeActive is already true then (tried: the Run still hung), so wait
	-- out 3 s from the script's start, as a Run usually needs. Later sessions in a Studio kept
	-- open wait for the last one to end (EditModeActive) instead.
	-- shortcut: a fixed wait, measured on one machine; replace it if Studio exposes idleness.
	"	if clients == 0 and fresh then",
	"		task.wait(math.max(0, 3 - (os.clock() - booted)))",
	"	end",
	"	mark('start')",
	"	local started = os.clock()",
	"	local ok, result = start()",
	-- Studio can end a test started from RunScript at once, before the place is idle
	-- (devforum 4921336); one retry after it settles covers it.
	"	if ok and result == nil and os.clock() - started < 3 then",
	"		task.wait(3)",
	"		ok, result = start()",
	"	end",
	"	mark('returned')",
	"	restoreNetwork()",
	"	if not ok then",
	'		return fail("Studio could not start the test: " .. tostring(result))',
	"	elseif result == nil then",
	'		return fail("the test session ended without a result (the server stopped or crashed before the spec finished)")',
	-- A server of an earlier session that Studio stopped early can still end the next one.
	'	elseif type(result) ~= "table" or result.file ~= request.file then',
	'		return fail("the test session ended without a result: it returned another session\'s")',
	"	end",
	"	result.networkReset = reset",
	"	return result",
	"end",
}, "\n")

local HEADER = table.concat({
	"--!nocheck",
	"-- Written by Playthrough for one run; safe to delete.",
	'local HttpService = game:GetService("HttpService")',
	'local StudioTestService = game:GetService("StudioTestService")',
	'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
	"local booted = os.clock()",
	MARK_FUNCTION,
}, "\n")

-- `emit(result)` prints a result into the log in numbered chunks, so no line is long enough to be cut.
local EMIT = table.concat({
	"local function emit(result)",
	"	local text = HttpService:JSONEncode(result)",
	`	local size = {boot.CHUNK}`,
	"	local count = math.max(1, math.ceil(#text / size))",
	"	for index = 1, count do",
	`		print({string.format("%q", boot.MARKER)} .. index .. "/" .. count .. " " .. string.sub(text, (index - 1) * size + 1, index * size))`,
	"	end",
	"end",
}, "\n")

function boot.script(request: Request): string
	local payload = serde.encode("json", request)
	return table.concat({
		HEADER,
		mark("boot"),
		RUN_ONE,
		EMIT,
		`local request = HttpService:JSONDecode([==[{payload}]==])`,
		"emit(runOne(request, true))",
		"",
	}, "\n")
end

-- Seconds the loop waits for the last session to end before it starts the next.
boot.IDLE_TIMEOUT = 30

-- The boot script that keeps Studio open: it asks `url` (the CLI's host, studio/host.luau) for a
-- spec file, runs it in a fresh test session, posts the result, and asks again until the CLI says
-- stop or cannot be reached. HTTP is on only while it talks to the CLI: each session starts with
-- the game's own HttpEnabled, as a session started by boot.script does.
function boot.loop(url: string): string
	return table.concat({
		HEADER,
		mark("boot"),
		RUN_ONE,
		EMIT,
		"local ownHttp = HttpService.HttpEnabled",
		`local base = {string.format("%q", url)}`,
		"local function call(method, path, body)",
		"	HttpService.HttpEnabled = true",
		"	local ok, response = pcall(HttpService.RequestAsync, HttpService, {",
		"		Url = base .. path,",
		"		Method = method,",
		'		Headers = { ["Content-Type"] = "application/json" },',
		"		Body = if body then HttpService:JSONEncode(body) else nil,",
		"	})",
		"	HttpService.HttpEnabled = ownHttp",
		"	if not ok or not response.Success then",
		"		return false, nil",
		"	end",
		'	return true, if response.Body ~= "" then HttpService:JSONDecode(response.Body) else nil',
		"end",
		"local fresh = true",
		"while true do",
		'	local reached, job = call("GET", "/next")',
		"	if not reached or (job and job.stop) then",
		"		break",
		"	end",
		"	if job and job.request then",
		"		if not fresh then",
		"			marks = {}",
		"			mark('boot')",
		"		end",
		"		local deadline = os.clock() + " .. boot.IDLE_TIMEOUT,
		"		while not StudioTestService.EditModeActive and os.clock() < deadline do",
		"			task.wait(0.05)",
		"		end",
		"		local result = runOne(job.request, fresh)",
		"		fresh = false",
		"		result.marks = result.marks or {}",
		"		for name, at in marks do",
		"			result.marks[name] = result.marks[name] or at",
		"		end",
		'		if not call("POST", "/result", result) then',
		-- Into the log instead, where the CLI looks once this Studio has quit.
		"			emit(result)",
		"			break",
		"		end",
		"	end",
		"end",
		"",
	}, "\n")
end

-- What an integration session runs: the spec files of one batch, in order, and how.
export type SessionRequest = {
	files: { { file: string, path: { string }, game: { string }?, names: { string }?, snapshots: any? } },
	grep: string?,
	grepInvert: string?,
	coverage: boolean?,
	retries: number,
	maxFailures: number,
	timeout: number,
}

-- The boot script of an integration session: one Run session (the server alone) for every file
-- of the batch. The server prints each file's result as it ends; this prints the end marker
-- ({ done = true, ran, coverage }) when the session ends, or { sessionError } when it never ran.
function boot.session(request: SessionRequest): string
	local payload = serde.encode("json", request)
	return table.concat({
		HEADER,
		mark("boot"),
		`local args = HttpService:JSONDecode([==[{payload}]==])`,
		"args.playthrough = true",
		"args.integration = true",
		EMIT,
		-- See boot.script: a Run asked for before the place is idle never ends, and one can end at once.
		"task.wait(math.max(0, 3 - (os.clock() - booted)))",
		mark("start"),
		"local started = os.clock()",
		"local ok, result = pcall(StudioTestService.ExecuteRunModeAsync, StudioTestService, args)",
		"if ok and result == nil and os.clock() - started < 3 then",
		"	task.wait(3)",
		"	ok, result = pcall(StudioTestService.ExecuteRunModeAsync, StudioTestService, args)",
		"end",
		mark("returned"),
		"if not ok then",
		'	emit({ sessionError = "Studio could not start the session: " .. tostring(result) })',
		'elseif type(result) == "table" and result.done then',
		"	emit(result)",
		"end",
		"",
	}, "\n")
end

-- The timing marks in a Studio log: name -> Unix milliseconds, the first of each.
function boot.marks(log: string): { [string]: number }
	local marks: { [string]: number } = {}
	for name, at in string.gmatch(log, Protocol.TIMING_MARKER .. "(%a+) (%d+)") do
		marks[name] = marks[name] or tonumber(at) :: number
	end
	return marks
end

-- Seconds per phase of a Studio run, from its marks and when the process started and ended:
--   launch    Studio starting and loading the place, until the boot script runs
--   wait      the boot script's wait before asking for a session
--   start     the session starting, until the server harness runs
--   join      the players joining (end-to-end)
--   tests     the tests
--   teardown  the session ending and Studio quitting
-- A phase whose marks are missing (the run died before them) is left out. `server` is the marks
-- a result carried, from a server whose prints went to its own log (a multiplayer test).
function boot.timings(
	log: string,
	launchedAt: number,
	exitedAt: number,
	server: { [string]: number }?
): { [string]: number }
	local marks = boot.marks(log)
	for name, at in server or {} :: { [string]: number } do
		marks[name] = marks[name] or at
	end
	marks.launched, marks.exited = launchedAt, exitedAt
	marks.joined = marks.joined or marks.server -- an integration session has no players
	local out = {}
	for _, phase in
		{
			{ "launch", "launched", "boot" },
			{ "wait", "boot", "start" },
			{ "start", "start", "server" },
			{ "join", "server", "joined" },
			{ "tests", "joined", "tests" },
			{ "teardown", "tests", "exited" },
		}
	do
		local from, to = marks[phase[2]], marks[phase[3]]
		if from and to then
			out[phase[1]] = math.max(0, to - from) / 1000
		end
	end
	return out
end

-- The results printed in a Studio log, in order. A result is printed as numbered chunks
-- ("PLAYTHROUGH_RESULT 1/3 {...") after the log's own prefix; Studio also echoes the boot
-- script's source into its log, whose marker line has no "n/m" and is skipped.
function boot.results(log: string): { any }
	local found = {}
	-- Chunks print in order; one out of order means a line was lost, and that result is dropped.
	local parts: { string } = {}
	for line in string.gmatch(log, "[^\r\n]+") do
		local start = string.find(line, boot.MARKER, 1, true)
		if start then
			local index, count, chunk = string.match(string.sub(line, start + #boot.MARKER), "^(%d+)/(%d+) (.*)$")
			if index and count and chunk then
				local position, total = tonumber(index) :: number, tonumber(count) :: number
				if position == 1 then
					parts = {}
				end
				if position == #parts + 1 then
					table.insert(parts, chunk)
					if position == total then
						local ok, decoded = pcall(function()
							return serde.decode("json", table.concat(parts))
						end)
						if ok then
							table.insert(found, decoded)
						end
						parts = {}
					end
				else
					parts = {}
				end
			end
		end
	end
	return found
end

-- The network values a run applied and did not put back (Studio was stopped in between), from
-- its log; nil when it applied none or restored them. The echo of the boot script's own source
-- also holds the markers, followed by a quote, so only the printed forms count.
function boot.unrestoredNetwork(log: string): { [string]: number }?
	local before: { [string]: number }? = nil
	for line in string.gmatch(log, "[^\r\n]+") do
		local start = string.find(line, boot.NETWORK_BEFORE .. "{", 1, true)
		if start then
			local ok, decoded = pcall(function()
				return serde.decode("json", string.sub(line, start + #boot.NETWORK_BEFORE))
			end)
			before = if ok then decoded else nil
		elseif string.match(line, boot.NETWORK_RESTORED .. "%s*$") then
			before = nil
		end
	end
	return before
end

-- Whether a run put back values an earlier, stopped run left applied.
function boot.networkReset(log: string): boolean
	for line in string.gmatch(log, "[^%c]+") do
		if string.match(line, boot.NETWORK_RESET .. "%s*$") then
			return true
		end
	end
	return false
end

return boot
