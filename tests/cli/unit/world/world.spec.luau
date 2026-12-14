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
			expect(log).toEqual({ { slept = 2, clock = 2, unix = 0 } })
			expect(w:stats().threads).toBe(0)
			expect(Clock.nap(3)).toBe(5)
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
