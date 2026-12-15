--!strict
local net = require("@lune/net")
local serde = require("@lune/serde")
local task = require("@lune/task")
local Playthrough = require("../../../packages/runtime/src")
local boot = require("../../../packages/cli/src/studio/boot")
local host = require("../../../packages/cli/src/studio/host")
local test, expect = Playthrough.test, Playthrough.expect

local REQUEST: boot.Request = { file = "e2e/Shop.e2e.luau", path = { "e2e", "Shop.e2e" } }

return Playthrough.spec(function()
	test("a kept-open Studio's loop takes a file and posts its result back", function()
		local studios = host.new("unused", false, true)
		expect(studios.url).toContain("http://127.0.0.1:")
		-- What boot.loop does in Studio: ask for a file, run it, post the result.
		local asked: any = nil
		task.spawn(function()
			local response = net.request(`{studios.url}/1/next`)
			asked = serde.decode("json", response.body)
			net.request({
				url = `{studios.url}/1/result`,
				method = "POST",
				body = serde.encode("json", { file = asked.request.file, tests = {}, logs = {}, seconds = 1 }),
			})
		end)
		local result, taken = host.offer(studios, 1, REQUEST, 10, function()
			return true
		end)
		expect(taken).toBe(true)
		expect(asked.request.path).toEqual({ "e2e", "Shop.e2e" })
		expect(result.file).toBe("e2e/Shop.e2e.luau")
		-- Without the run's token in the path, nothing is handed out.
		local stranger = net.request(`{string.gsub(studios.url, "/%x+$", "/0000")}/1/next`)
		expect(stranger.statusCode).toBe(404)
		host.close(studios)
	end)

	test("no result: offer gives up when the Studio is gone or the time is up", function()
		local studios = host.new("unused", false, true)
		local result, taken = host.offer(studios, 2, REQUEST, 10, function()
			return false
		end)
		expect(result).toBeNil()
		expect(taken).toBe(false)
		expect(host.offer(studios, 2, REQUEST, 0.1, function()
			return true
		end)).toBeNil()
		host.close(studios)
	end)

	test("reuse off starts no server", function()
		expect(host.new("unused", false, false).url).toBe("")
	end)

	test("the loop script talks to the given address and keeps the game's own HttpEnabled", function()
		local source = boot.loop("http://127.0.0.1:34880/abc/1")
		expect(source).toContain('"http://127.0.0.1:34880/abc/1"')
		expect(source).toContain("HttpService.HttpEnabled = ownHttp")
		expect(source).toContain("runOne(job.request, fresh)")
	end)
end)
