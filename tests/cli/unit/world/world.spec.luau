--!strict
-- Playthrough.world: project code required in a world over the fixture's sourcemap
-- (fixtures/world), mocks, stubs, fired events, engine-owned values, callbacks, the clock and
-- the counts world:stats gives.
local Mock = require("../../../../packages/runtime/src/Shared/Doubles/Mock")
local Playthrough = require("../../../../packages/runtime/src")
local instances = require("../../../../packages/cli/src/unit/instances")
local world = require("../../../../packages/cli/src/unit/world")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe

local LAMP = "fixtures/world/src/server/Lamp.luau"

local function fixture(options: any?): any
	local tree = assert(instances.fromProject("fixtures/world/default.project.json", "rojo"))
	return world.new({ runtime = "packages/runtime/src", tree = tree }, options, Mock)
end

return Playthrough.spec(function()
	describe("require", function()
		test("loads project code with script and game from the world's own tree", function()
			local w = fixture()
			local Lamp = w:require(LAMP)
			local lamp = Lamp.build()
			expect(lamp.Parent).toBe(w.game:GetService("Workspace"))
			expect(Lamp.kind(lamp)).toBe("Instance")
			expect(w:stats().requires).toBe(2)
		end)

		test("gives each world its own module cache", function()
			local first, second = fixture(), fixture()
			expect(first:require(LAMP)).never.toBe(second:require(LAMP))
			expect(first:require(LAMP)).toBe(first:require(LAMP))
		end)

		test("mocks a module for every require of it in that world", function()
			local w = fixture()
			w:mock("fixtures/world/src/shared/Format", function()
				return "mocked"
			end)
			local lamp = w:require(LAMP).build()
			local prompt = lamp:FindFirstChildOfClass("ProximityPrompt")
			lamp:SetAttribute("On", true)
			expect(prompt.ActionText).toBe("mocked")
		end)
	end)

	test("keeps what the world's code printed and warned, for world:output", function()
		local w = fixture()
		w:require("fixtures/world/src/server/Talk.luau")
		expect(w:output()).toEqual({
			{ kind = "print", text = "loaded 1 nil" },
			{ kind = "warn", text = "careful" },
		})
		expect(fixture():output()).toEqual({})
	end)

	test("a world nothing holds is freed, even with a stub that refers back to it", function()
		local freed: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		do
			local w = fixture()
			local holder = { world = w }
			w:stub("HttpService", "GetSecret", function()
				return holder
			end)
			freed[w] = true
		end
		for _ = 1, 50 do
			if next(freed) == nil then
				break
			end
			for _ = 1, 2000 do
				local _garbage = table.create(64)
			end
		end
		expect(next(freed)).toBeNil()
	end)

	describe("events", function()
		test("fires engine events with world:fire, and the place's SignalBehavior runs handlers at once", function()
			local w = fixture()
			local lamp = w:require(LAMP).build()
			local player = w.Instance.new("Player")
			w:set(player, "UserId", 42)
			w:fire(lamp:FindFirstChildOfClass("ProximityPrompt"), "Triggered", player)
			expect(lamp:GetAttribute("On")).toBe(true)
			expect(lamp:GetAttribute("By")).toBe(42)
			expect(function()
				w:fire(lamp, "Triggered")
			end).toThrow("Triggered is not an event of Part")
		end)

		test("defers handlers to the next resumption point under Deferred", function()
			local w = Playthrough.world({ signals = "deferred" })
			local part = w.Instance.new("Part")
			local names = {}
			part.Changed:Connect(function(property: string)
				table.insert(names, property)
			end)
			part.Name = "Lamp"
			expect(names).toEqual({})
			w:advance(0)
			expect(names).toEqual({ "Name" })
		end)

		test("an error in a world thread is raised by the world call that ran it", function()
			local w = Playthrough.world()
			local event = w.Instance.new("BindableEvent")
			event.Event:Connect(function()
				error("handler broke")
			end)
			expect(function()
				w:fire(event, "Event")
			end).toThrow("handler broke")
		end)
	end)

	describe("stub, set and callback", function()
		test("an engine method with no stand-in errors and names world:stub", function()
			local w = Playthrough.world()
			local humanoid = w.Instance.new("Humanoid")
			expect(function()
				humanoid:MoveTo(Vector3.zero)
			end).toThrow("Humanoid:MoveTo has no stand-in in unit specs: world:stub it")
			local moveTo = w:stub("Humanoid", "MoveTo")
			humanoid:MoveTo(Vector3.one)
			expect(moveTo).toHaveBeenCalledWith(humanoid, Vector3.one)
			local own = w:stub(humanoid, "MoveTo", function()
				return "own"
			end)
			expect(humanoid:MoveTo(Vector3.zero)).toBe("own")
			expect(own).toHaveBeenCalledTimes(1)
			expect(function()
				w:stub("Humanoid", "Health")
			end).toThrow("Health is not a method of Humanoid")
		end)

		test("a stub without an implementation spies on the built-in or Lune's own method", function()
			local w = Playthrough.world()
			local folder = w.Instance.new("Folder")
			w.Instance.new("Part", folder).Name = "Inside"
			local find = w:stub(folder, "FindFirstChild")
			expect(folder:FindFirstChild("Inside").Name).toBe("Inside")
			expect(find).toHaveBeenCalledWith(folder, "Inside")
		end)

		test("a class's value is what each instance the engine gave none reads, until its own", function()
			local w = Playthrough.world()
			w:set("GuiBase2d", "AbsoluteSize", Vector2.new(380, 40))
			local frame = w.Instance.new("Frame")
			expect(frame.AbsoluteSize).toBe(Vector2.new(380, 40))
			w:set(frame, "AbsoluteSize", Vector2.new(10, 10))
			expect(frame.AbsoluteSize).toBe(Vector2.new(10, 10))
			expect(w.Instance.new("TextLabel").AbsoluteSize).toBe(Vector2.new(380, 40))
			expect(function()
				w:set("Sword", "Damage", 5)
			end).toThrow("world:set: Sword is not a Roblox class")
		end)

		test("sets engine-owned values Lune has no default for, firing their change signals", function()
			local w = Playthrough.world({ signals = "immediate" })
			local humanoid = w.Instance.new("Humanoid")
			expect(function()
				return humanoid.Health
			end).toThrow("Humanoid.Health has no value in unit specs until the engine sets one: world:set it")
			local heard = 0
			humanoid:GetPropertyChangedSignal("Health"):Connect(function()
				heard += 1
			end)
			w:set(humanoid, "Health", 50)
			expect(humanoid.Health).toBe(50)
			expect(heard).toBe(1)
			local label = w.Instance.new("TextLabel")
			w:set(label, "AbsoluteSize", Vector2.new(100, 20))
			expect(label.AbsoluteSize).toBe(Vector2.new(100, 20))
		end)

		test("keeps the callbacks code assigns, for world:callback", function()
			local w = Playthrough.world()
			local remote = w.Instance.new("RemoteFunction")
			remote.OnServerInvoke = function(_, value: number)
				return value * 2
			end
			local invoke = w:callback(remote, "OnServerInvoke") :: any
			expect(invoke(nil, 21)).toBe(42)
			expect(function()
				return (remote :: any).OnServerInvoke
			end).toThrow("OnServerInvoke is a callback member of RemoteFunction")
		end)
	end)

	describe("advance", function()
		test("runs 60 Hz frames, then the delays due, and moves every clock", function()
			local w = fixture()
			local Lamp = w:require(LAMP)
			local lamp = Lamp.build()
			lamp:SetAttribute("On", true)
			expect(w:stats().timers).toBe(1)
			w:advance(1)
			expect(Lamp.frames).toBe(60)
			expect(lamp:GetAttribute("On")).toBe(true)
			w:advance(9)
			expect(lamp:GetAttribute("On")).toBe(false)
			expect(w:stats().timers).toBe(1) -- the off write scheduled its own delay
		end)

		test("task.wait on a world thread sleeps on the world's clock, and on the spec's thread advances it", function()
			local w = fixture()
			local Clock = w:require("fixtures/world/src/server/Clock.luau")
			local log = {}
			Clock.start(log)
			expect(w:stats().threads).toBe(1)
			w:advance(1.5)
			expect(#log).toBe(0)
			w:advance(0.5)
			expect(log).toEqual({ { slept = 2, clock = 1002, unix = 0 } })
			expect(w:stats().threads).toBe(0)
			expect(Clock.nap(3)).toBe(1005)
		end)
	end)

	describe("client side", function()
		test("has a LocalPlayer with its PlayerGui, and the StarterGui's screens cloned in on spawn", function()
			local w = Playthrough.world({ side = "client", userId = 9 })
			local players = w.game:GetService("Players")
			expect(players.LocalPlayer).toBe(w.player)
			expect(w.player.UserId).toBe(9)
			expect(w.player:FindFirstChildOfClass("PlayerScripts")).never.toBeNil()
			local hud = w.Instance.new("ScreenGui")
			hud.Name = "Hud"
			hud.Parent = w.game:GetService("StarterGui")
			w:spawn(w.player)
			local gui = w.player:FindFirstChildOfClass("PlayerGui")
			local copy = gui:FindFirstChild("Hud")
			expect(copy).never.toBeNil()
			expect(copy).never.toBe(hud)
			w:spawn(w.player)
			expect(#gui:GetChildren()).toBe(1) -- reset on spawn: replaced, not added
		end)

		test("renders frames, fires to the server only, and has no DataStores", function()
			local w = Playthrough.world({ side = "client" })
			local run = w.game:GetService("RunService")
			expect(run:IsClient()).toBe(true)
			local frames = 0
			run.PreRender:Connect(function()
				frames += 1
			end)
			w:advance(0.5)
			expect(frames).toBe(30)
			local remote = w.Instance.new("RemoteEvent")
			local fired = w:stub(remote, "FireServer")
			remote:FireServer("buy", 3)
			expect(fired).toHaveBeenCalledWith(remote, "buy", 3)
			expect(function()
				remote:FireAllClients()
			end).toThrow("FireAllClients can only be called from the server")
			expect(function()
				w.game:GetService("DataStoreService"):GetDataStore("Saves")
			end).toThrow("DataStoreService can't be used from the client")
		end)

		test("refuses userId on the server and unknown options", function()
			expect(function()
				Playthrough.world({ userId = 1 } :: any)
			end).toThrow("userId is for side")
			expect(function()
				Playthrough.world({ sid = "client" } :: any)
			end).toThrow("unknown option sid")
		end)
	end)

	describe("MarketplaceService", function()
		test(
			"purchase calls ProcessReceipt with Roblox's receipt, and offers it again on rejoin until granted",
			function()
				local w = Playthrough.world()
				local market = w.game:GetService("MarketplaceService")
				local receipts: { any } = {}
				local answers: { any } = {
					"fail",
					Enum.ProductPurchaseDecision.NotProcessedYet,
					Enum.ProductPurchaseDecision.PurchaseGranted,
				}
				market.ProcessReceipt = function(receipt)
					table.insert(receipts, receipt)
					local answer = table.remove(answers, 1)
					if answer == "fail" then
						error("store down", 0)
					end
					return answer
				end
				local player = w:join(7)
				expect(w:purchase(player, 99)).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
				expect(receipts[1].PlayerId).toBe(7)
				expect(receipts[1].ProductId).toBe(99)
				expect(receipts[1].CurrencyType).toBe(Enum.CurrencyType.Robux)
				expect(w:output()).toEqual({ { kind = "error", text = "store down" } })
				w:leave(player)
				w:join(7)
				w:leave(w.game:GetService("Players"):GetPlayerByUserId(7))
				w:join(7)
				expect(#receipts).toBe(3)
				expect(receipts[3].PurchaseId).toBe(receipts[1].PurchaseId)
				w:leave(w.game:GetService("Players"):GetPlayerByUserId(7))
				w:join(7)
				expect(#receipts).toBe(3)
			end
		)

		test("prompts do nothing for a stub to spy on, and their Finished events fire when the spec says", function()
			local w = Playthrough.world()
			local market = w.game:GetService("MarketplaceService")
			local prompt = w:stub("MarketplaceService", "PromptProductPurchase")
			local finished: { any } = {}
			market.PromptProductPurchaseFinished:Connect(function(userId, productId, bought)
				table.insert(finished, { userId, productId, bought })
			end)
			local player = w:join(7)
			market:PromptProductPurchase(player, 99)
			expect(prompt).toHaveBeenCalledWith(market, player, 99)
			w:fire(market, "PromptProductPurchaseFinished", 7, 99, true)
			expect(finished).toEqual({ { 7, 99, true } :: { any } })
		end)
	end)

	describe("server side", function()
		test("keeps saves in its own DataStores, and close runs BindToClose after the players leave", function()
			local w = Playthrough.world()
			local store = w.game:GetService("DataStoreService"):GetDataStore("Saves")
			store:SetAsync("1", { coins = 5 })
			expect(store:GetAsync("1")).toEqual({ coins = 5 })
			expect(Playthrough.world().game:GetService("DataStoreService"):GetDataStore("Saves"):GetAsync("1")).toBeNil()
			local player = w:join()
			local order = {}
			w.game:GetService("Players").PlayerRemoving:Connect(function()
				table.insert(order, "left")
			end)
			w.game:BindToClose(function()
				table.insert(order, "closed")
			end)
			w:close()
			expect(order).toEqual({ "left", "closed" })
			expect(player.Parent).toBeNil()
		end)

		test("kicks a player out, and a stub spies on the kick", function()
			local w = Playthrough.world()
			local player = w:join()
			local kick = w:stub(player, "Kick")
			player:Kick("bye")
			w:advance(0)
			expect(kick).toHaveBeenCalledWith(player, "bye")
			expect(player.Parent).toBeNil()
		end)

		test("a tween paused resumes with the time left, and a cancelled one completes as Cancelled", function()
			local w = Playthrough.world()
			local part = w.Instance.new("Part")
			local tweens = w.game:GetService("TweenService")
			local tween = tweens:Create(part, TweenInfo.new(1), { Transparency = 1 })
			tween:Play()
			w:advance(0.5)
			tween:Pause()
			w:advance(5)
			expect(part.Transparency).toBe(0)
			tween:Play()
			w:advance(0.5)
			expect(part.Transparency).toBe(1)
			local other = tweens:Create(part, TweenInfo.new(1), { Transparency = 0 })
			local states = {}
			other.Completed:Connect(function(state: any)
				table.insert(states, state)
			end)
			other:Play()
			other:Cancel()
			w:advance(2)
			expect(states).toEqual({ Enum.PlaybackState.Cancelled })
			expect(part.Transparency).toBe(1)
		end)
	end)

	test("counts what is live: connections, waiting threads, timers and instances", function()
		local w = Playthrough.world()
		local before = w:stats()
		local folder = w.Instance.new("Folder", w.game:GetService("Workspace"))
		local connection = folder.ChildAdded:Connect(function() end)
		expect(w:stats().connections).toBe(before.connections + 1)
		expect(w:stats().instances).toBe(before.instances + 1)
		connection:Disconnect()
		expect(connection.Connected).toBe(false)
		expect(w:stats().connections).toBe(before.connections)
	end)
end)
