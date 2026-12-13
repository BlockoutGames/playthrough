--!strict
local Playthrough = require("../../../packages/runtime/src")
local boot = require("../../../packages/cli/src/studio/boot")
local test, expect = Playthrough.test, Playthrough.expect

-- A result as Studio's log shows it: each chunk after Studio's own prefix.
local function logged(json: string, size: number): string
	local lines = { "2026-12-11T21:55:01Z,0.1,9594,6 [FLog::Output] Studio starting" }
	local count = math.max(1, math.ceil(#json / size))
	for index = 1, count do
		local chunk = string.sub(json, (index - 1) * size + 1, index * size)
		table.insert(
			lines,
			`2026-12-11T21:55:33Z,32.7,a09c,6,Info [FLog::CreatorOutput] {boot.MARKER}{index}/{count} {chunk}`
		)
	end
	return table.concat(lines, "\r\n")
end

return Playthrough.spec(function()
	test("a result split over several log lines is put back together", function()
		local json = '{"file":"e2e/Shop.e2e.luau","tests":[{"name":"opens","status":"passed"}],"seconds":2}'
		local found = boot.results(logged(json, 20))
		expect(#found).toBe(1)
		expect(found[1].file).toBe("e2e/Shop.e2e.luau")
		expect(found[1].tests[1].status).toBe("passed")
	end)

	test("the boot script's own source echoed into the log is not a result", function()
		local echo = `\tprint({string.format("%q", boot.MARKER)} .. index .. "/" .. count .. " " .. text)`
		expect(boot.results(echo)).toEqual({})
	end)

	test("a result with a missing chunk is dropped, not misread", function()
		local log = logged('{"file":"a","tests":[],"seconds":1}', 10)
		local lines = string.split(log, "\r\n")
		table.remove(lines, 3)
		expect(boot.results(table.concat(lines, "\n"))).toEqual({})
	end)

	test("chunks stay under Studio's 1022-character log line", function()
		expect(
			boot.CHUNK + #"2026-12-11T21:55:33.790Z,32.790409,a09c,6,Info [FLog::CreatorOutput] " + #boot.MARKER + 12
		).toBeLessThan(1022)
	end)

	test("the boot script carries the request and starts the right number of clients", function()
		local source = boot.script({ file = "e2e/Shop.e2e.luau", path = { "e2e", "Shop.e2e" }, grep = "buys" })
		expect(source).toContain('"file":"e2e/Shop.e2e.luau"')
		expect(source).toContain("ExecuteMultiplayerTestAsync(clients, args)")
		expect(source).toContain(`local size = {boot.CHUNK}`)
	end)

	test("network values applied and not put back are found in the log; restored ones are not", function()
		local prefix = "2026-12-12T04:19:28Z,3.8,74e0,6,Info [FLog::CreatorOutput] "
		-- Studio echoes the boot script's source too: its marker lines must not count.
		local echo = prefix .. 'print("PLAYTHROUGH_NETWORK_BEFORE " .. HttpService:JSONEncode(networkBefore))'
		local before = prefix .. 'PLAYTHROUGH_NETWORK_BEFORE {"InboundNetworkMinDelayMs":20}'
		local restored = prefix .. "PLAYTHROUGH_NETWORK_RESTORED"
		local echoRestored = prefix .. 'print("PLAYTHROUGH_NETWORK_RESTORED")'
		local left = boot.unrestoredNetwork(table.concat({ echo, echoRestored, before }, "\n"))
		expect(left).toEqual({ InboundNetworkMinDelayMs = 20 })
		expect(boot.unrestoredNetwork(table.concat({ echo, before, restored }, "\n"))).toBeNil()
		expect(boot.unrestoredNetwork(echo)).toBeNil()
		expect(boot.networkReset(prefix .. "PLAYTHROUGH_NETWORK_RESET")).toBe(true)
		expect(boot.networkReset(prefix .. 'print("PLAYTHROUGH_NETWORK_RESET")')).toBe(false)
	end)

	test("a request to put network values back comes first in the script", function()
		local source = boot.script({ file = "a", path = { "a" }, restoreNetwork = { InboundNetworkMinDelayMs = 0 } })
		local reset = string.find(source, "request.restoreNetwork", 1, true) :: number
		local spec = string.find(source, "pcall(require, node)", 1, true) :: number
		expect(reset).toBeLessThan(spec)
	end)

	test("phase timings come from the marks in the log, not the script's echoed source", function()
		local prefix = "2026-12-11T21:55:33Z,32.7,a09c,6,Info [FLog::CreatorOutput] "
		local log = table.concat({
			prefix .. 'print("PLAYTHROUGH_TIMING boot " .. DateTime.now().UnixTimestampMillis)',
			prefix .. "PLAYTHROUGH_TIMING boot 1500",
			prefix .. "PLAYTHROUGH_TIMING start 4500",
			prefix .. "PLAYTHROUGH_TIMING server 6000",
			prefix .. "PLAYTHROUGH_TIMING tests 8000",
		}, "\n")
		expect(boot.marks(log).boot).toBe(1500)
		-- No players joined: the join phase is empty and the tests start with the server.
		expect(boot.timings(log, 1000, 9000)).toEqual({
			launch = 0.5,
			wait = 3,
			start = 1.5,
			join = 0,
			tests = 2,
			teardown = 1,
		})
		-- A run that died before the server leaves the later phases out.
		expect(boot.timings(prefix .. "PLAYTHROUGH_TIMING boot 1500", 1000, 9000)).toEqual({ launch = 0.5 })
		-- A multiplayer server prints to its own log, so its marks come with the result.
		local edit = prefix .. "PLAYTHROUGH_TIMING boot 1500\n" .. prefix .. "PLAYTHROUGH_TIMING start 1600"
		local phases = boot.timings(edit, 1000, 9000, { server = 3600, joined = 6600, tests = 7600 })
		expect(phases.start).toBe(2)
		expect(phases.join).toBe(3)
		expect(phases.teardown).toBe(1.4)
	end)
end)
