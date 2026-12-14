--!strict
-- What a test does through `session:client(n)`, carried out by a client world's harness: input
-- through VirtualInput, client functions, remotes fired from the client, leaving the test.
local Playthrough = require("../../../packages/runtime/src")
local session = require("../session")
local test, expect = Playthrough.test, Playthrough.expect

-- The calls VirtualInput got, as "Method arg, arg".
local function calls(sent: { session.Sent }, method: string?): { string }
	local out = {}
	for _, call in sent do
		if method == nil or call.method == method then
			local args = {}
			for _, value in call.args do
				table.insert(args, if type(value) == "table" then `Wheel {value.Wheel}` else tostring(value))
			end
			table.insert(out, `{call.method} {table.concat(args, ", ")}`)
		end
	end
	return out
end

-- A session with one client ready.
local function joined(before: ((world: any, folder: any) -> ())?): (any, any, any, { session.Sent })
	local server, s = session.server()
	local client, _, sent = session.client(server, before)
	s:waitForClients(1, 10)
	return s:client(1), server, client, sent
end

-- A RemoteEvent and a RemoteFunction at ReplicatedStorage.Remotes in a world.
local function remotes(world: any): (any, any)
	local folder = world.Instance.new("Folder")
	folder.Name = "Remotes"
	local event = world.Instance.new("RemoteEvent", folder)
	event.Name = "Buy"
	local fn = world.Instance.new("RemoteFunction", folder)
	fn.Name = "Price"
	folder.Parent = world.game:GetService("ReplicatedStorage")
	return event, fn
end

return Playthrough.spec(function()
	test("keys go to VirtualInput: a chord holds its modifiers, and hold waits between down and up", function()
		local player, _, _, sent = joined()
		player:press("Shift+E")
		player:keyDown("space")
		player:keyUp("Space")
		player:hold("w", 0.5)
		player:type("hello")
		expect(calls(sent)).toEqual({
			"SendKey true, Enum.KeyCode.LeftShift, false",
			"SendKey true, Enum.KeyCode.E, false",
			"SendKey false, Enum.KeyCode.E, false",
			"SendKey false, Enum.KeyCode.LeftShift, false",
			"SendKey true, Enum.KeyCode.Space, false",
			"SendKey false, Enum.KeyCode.Space, false",
			"SendKey true, Enum.KeyCode.W, false",
			"SendKey false, Enum.KeyCode.W, false",
			"SendTextInput hello",
		})
	end)

	test("the mouse moves, clicks and wheels at GUI points, below the top bar", function()
		local player, _, _, sent = joined()
		player:mouseMove(Vector2.new(10, 20))
		player:mouseClick(Vector2.new(30, 40), { button = "right", count = 2 })
		player:wheel(Vector2.new(5, 5), -3)
		expect(calls(sent)).toEqual({
			"SendMousePosition 10, 78",
			"SendMousePosition 30, 98",
			"SendMouseButton 30, 98, Enum.UserInputType.MouseButton2, true, 0",
			"SendMouseButton 30, 98, Enum.UserInputType.MouseButton2, false, 0",
			"SendMouseButton 30, 98, Enum.UserInputType.MouseButton2, true, 1",
			"SendMouseButton 30, 98, Enum.UserInputType.MouseButton2, false, 1",
			"SendPointerAction 5, 63, Wheel -3",
		})
	end)

	test("an unknown key or mouse button is refused, saying what to use", function()
		local player = joined()
		expect(function()
			player:press("Nope")
		end).toThrow('client 1: unknown key "Nope": use a KeyCode name such as "E" or "Return"')
		expect(function()
			player:mouseClick(Vector2.zero, { button = "side" })
		end).toThrow('unknown mouse button "side": left, right or middle')
		expect(function()
			player:press("+")
		end).toThrow('press expects a key, such as "E" or "Shift+E"')
	end)

	test("a click over Roblox's own interface says why it cannot be clicked", function()
		local player, _, client = joined()
		local problem = "SendMouseButton: cannot send input over CoreGUI"
		client:stub("UserInputService", "CreateVirtualInput", function()
			return {
				SendMousePosition = function() end,
				SendMouseButton = function()
					error(problem, 0)
				end,
			}
		end)
		expect(function()
			player:mouseClick(Vector2.new(4, 2))
		end).toThrow("client 1: a Roblox interface (the top bar, chat or a menu) is over this point (4, 2)")
		problem = "the window lost focus"
		expect(function()
			player:mouseClick(Vector2.new(4, 2))
		end).toThrow("client 1: the window lost focus")
	end)

	test("outside a Studio test session there is no VirtualInput to drive", function()
		local player, _, client = joined()
		client:stub("UserInputService", "CreateVirtualInput", function()
			return nil
		end)
		expect(function()
			player:press("E")
		end).toThrow("VirtualInput is unavailable: Playthrough drives input only in a Studio test session")
	end)

	test("snapshot is the outline of what the player sees", function()
		local player, _, client = joined()
		local ui = session.builder(client)
		ui("ScreenGui", { Name = "Shop" }, {
			ui("TextLabel", { Name = "Coins", Text = "Coins: 5" }),
			ui("TextButton", { Name = "Buy", Text = "Buy" }),
		}).Parent =
			client.player.PlayerGui
		expect(player:snapshot()).toBe('- ScreenGui Shop\n  - TextLabel "Coins: 5" #Coins\n  - TextButton "Buy" #Buy')
	end)

	test("call runs a client function on that client and returns all it returned", function()
		local name = "where"
		local player = joined(function(client: any, folder: any)
			local module = client.Instance.new("ModuleScript")
			module.Name = "Spec"
			module.Parent = folder.Root
			local runtime = client:require(`{session.RUNTIME}/init.luau`)
			client:mock(module, {
				where = runtime.clientFunction(name, function(a: number, b: number)
					return client.player.Name, a + b, nil
				end),
			})
		end)
		local clientFunction = { kind = "PlaythroughClientFunction", name = name } :: any
		local results = table.pack(player:call(clientFunction, 2, 3))
		expect(results.n).toBe(3)
		expect(results[1]).toBe(player.player.Name)
		expect(results[2]).toBe(5)
		expect(function()
			player:call({ kind = "PlaythroughClientFunction", name = "missing" } :: any)
		end).toThrow('no client function "missing" in Spec')
		expect(function()
			player:call(function() end :: any)
		end).toThrow("call expects a Playthrough.clientFunction")
	end)

	test("fireServer and invokeServer reach the server's remotes as that player", function()
		local player, server, client = joined()
		local event, fn = remotes(server)
		remotes(client)
		local heard = {}
		event.OnServerEvent:Connect(function(from: any, item: string, count: number)
			table.insert(heard, { from.UserId, item, count })
		end)
		fn.OnServerInvoke = function(_: any, item: string)
			return #item, "coins"
		end
		player:fireServer("Buy", "sword", 2)
		server:advance(0.1)
		expect(heard).toEqual({ { player.player.UserId, "sword", 2 } })
		local answer = table.pack(player:invokeServer("ReplicatedStorage.Remotes.Price", "sword"))
		expect({ answer.n, answer[1], answer[2] } :: { any }).toEqual({ 2, 5, "coins" } :: { any })
		expect(function()
			player:fireServer("Missing")
		end).toThrow('no RemoteEvent named "Missing"')
	end)

	test("remoteEvents are what the server sent this client since the test started", function()
		local player, server, client = joined()
		local event = remotes(server)
		remotes(client)
		server:advance(1.5) -- a remote added after the session started is listened to a second later
		local s = player._session
		s._testStarted = server.game.Workspace:GetServerTimeNow()
		event:FireClient(player.player, "sale", 10)
		server:advance(0.1)
		local events = player:remoteEvents("Buy")
		expect(#events).toBe(1)
		expect(events[1].path).toBe("ReplicatedStorage.Remotes.Buy")
		expect(events[1].args).toEqual({ "sale", 10 } :: { any })
		expect(events[1].at).toBeGreaterThanOrEqual(0)
		expect(player:remoteEvents("Other")).toEqual({})
	end)

	test("a spec that does not record remotes says so when asked for them", function()
		local player = joined(function(_: any, folder: any)
			folder:SetAttribute("RecordRemotes", false)
		end)
		expect(function()
			player:remoteEvents()
		end).toThrow("remote events are not recorded in this spec (recordRemotes = false)")
	end)

	test("leave disconnects the player, unless Studio says it cannot leave yet", function()
		local player, server, client = joined()
		local can = false
		client:stub("StudioTestService", "CanLeaveTest", function()
			return can
		end)
		client:stub("StudioTestService", "LeaveTest", function()
			server:leave(player.player)
		end)
		expect(function()
			player:leave()
		end).toThrow("this client cannot leave the test right now")
		can = true
		player:leave()
		expect(player.player.Parent).toBeNil()
		expect(function()
			player:press("E")
		end).toThrow(`client 1 ({player.player.Name}) has left the test`)
	end)
end)
