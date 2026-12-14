--!strict
-- The session a test gets, over a server world and client worlds running the real harnesses.
local Playthrough = require("../../../packages/runtime/src")
local session = require("../session")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec(function()
	test("clients are numbered in the order their players joined, once their harness is ready", function()
		local server, s = session.server()
		local first = session.client(server)
		local second = session.client(server)
		s:waitForClients(2, 10)
		expect(s:client(1).player.UserId).toBe(first.player.UserId)
		expect(s:client(2).player.UserId).toBe(second.player.UserId)
		expect(function()
			s:client(3)
		end).toThrow("there is no client 3: the session has 2")
	end)

	test("a click goes to the element's centre, below the top bar", function()
		local server, s = session.server()
		local client, _, sent = session.client(server)
		local ui = session.builder(client)
		ui("ScreenGui", { Name = "Shop" }, {
			ui("TextButton", { Name = "Buy", Text = "Buy", AbsolutePosition = Vector2.new(100, 200) }),
		}).Parent =
			client.player.PlayerGui
		s:waitForClients(1, 10)
		s:client(1):getByText("Buy"):click()
		local positions = {}
		for _, call in sent do
			if call.method == "SendMouseButton" then
				table.insert(positions, call.args[1])
			end
		end
		expect(positions).toEqual({ Vector2.new(200, 283), Vector2.new(200, 283) })
	end)
end)
