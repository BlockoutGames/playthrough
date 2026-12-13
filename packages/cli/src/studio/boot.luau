--!strict
-- The script Studio runs from the command line (`--task RunScript`). It is a plugin-level
-- script in the edit DataModel: it reads the spec's options, starts a multiplayer test with
-- that many clients, and prints the result on one line the CLI picks out of Studio's log.
--
-- One spec file per Studio launch: Studio does not reliably start a second multiplayer test
-- from the same script once the first has ended.

local serde = require("@lune/serde")

local boot = {}

boot.MARKER = "PLAYTHROUGH_RESULT "
-- Studio cuts log lines at 1022 characters, its own prefix included.
boot.CHUNK = 800

export type Request = { file: string, path: { string }, grep: string?, coverage: boolean?, trace: boolean? }

function boot.script(request: Request): string
	local payload = serde.encode("json", request)
	return table.concat({
		"--!nocheck",
		"-- Written by Playthrough for one run; safe to delete.",
		'local HttpService = game:GetService("HttpService")',
		'local StudioTestService = game:GetService("StudioTestService")',
		'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
		`local request = HttpService:JSONDecode([==[{payload}]==])`,
		-- In chunks of a few KB, numbered, so no log line is long enough to be cut.
		"local function emit(result)",
		"	local text = HttpService:JSONEncode(result)",
		`	local size = {boot.CHUNK}`,
		"	local count = math.max(1, math.ceil(#text / size))",
		"	for index = 1, count do",
		`		print({string.format("%q", boot.MARKER)} .. index .. "/" .. count .. " " .. string.sub(text, (index - 1) * size + 1, index * size))`,
		"	end",
		"end",
		"local function fail(message)",
		"	emit({ file = request.file, tests = {}, logs = {}, seconds = 0, error = message })",
		"end",
		'local node = ReplicatedStorage:FindFirstChild("Playthrough")',
		'node = node and node:FindFirstChild("Root")',
		"for _, name in request.path do",
		"	node = node and node:FindFirstChild(name)",
		"end",
		"if not node then",
		'	return fail("the spec module is missing from the test place")',
		"end",
		"local loaded, spec = pcall(require, node)",
		'if not loaded or type(spec) ~= "table" or spec.kind ~= "PlaythroughSpec" then',
		'	return fail(if loaded then "the spec module does not return Playthrough.spec(...)" else "the spec failed to load: " .. tostring(spec))',
		"end",
		"local clients = spec.options.clients or 1",
		"local args = { playthrough = true, spec = request.path, file = request.file, grep = request.grep, coverage = request.coverage, trace = request.trace }",
		"local function start()",
		"	return pcall(function()",
		"		return StudioTestService:ExecuteMultiplayerTestAsync(clients, args)",
		"	end)",
		"end",
		"local started = os.clock()",
		"local ok, result = start()",
		-- Studio can end a test started from RunScript at once, before the place is idle
		-- (devforum 4921336); one retry after it settles covers it.
		"if ok and result == nil and os.clock() - started < 3 then",
		"	task.wait(3)",
		"	ok, result = start()",
		"end",
		"if not ok then",
		'	fail("Studio could not start the test: " .. tostring(result))',
		"elseif result == nil then",
		'	fail("the test session ended without a result (the server stopped or crashed before the spec finished)")',
		"else",
		"	emit(result)",
		"end",
		"",
	}, "\n")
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

return boot
