--!strict
-- The commands a client harness carries out for the server, by name. Each takes the command's
-- arguments and returns the reply's value; an error becomes a refused reply with the screen.

local Players = game:GetService("Players")
local StudioTestService = game:GetService("StudioTestService")
local Actions = require("./Input/Actions")
local Budgets = require("./Budgets")
local Input = require("./Input/Input")
local Leaks = require("../Shared/Leaks")
local Matchers = require("./Query/Matchers")
local Network = require("../Roblox/Network")
local Protocol = require("../Shared/Protocol")
local Reads = require("./Query/Reads")
local Snapshot = require("./Query/Snapshot")
local Spec = require("../Shared/Spec/Spec")
local Survey = require("../Roblox/Survey")
local World = require("./Input/World")

local Commands = {}

local SPEC_TIMEOUT = 10 -- seconds for a spec module to replicate to the client

export type Handler = (args: any) -> any

local function findSpec(root: Instance, path: { string }): ModuleScript
	local node: Instance = root
	for _, name in path do
		node = node:WaitForChild(name, SPEC_TIMEOUT) :: Instance
		assert(node, `spec module {table.concat(path, "/")} is missing on the client`)
	end
	return node :: ModuleScript
end

-- What the harness shares with the commands: the recorder of what the server sent.
export type State = { network: Network.Recorder? }

-- The handlers, given the folder the specs were copied into (Playthrough.Root).
function Commands.new(root: Instance, state: State): { [string]: Handler }
	return {
		action = function(args)
			return Actions.run(args.action, args.steps, args.params or {}, args.timeout)
		end,
		waitFor = function(args)
			Actions.waitFor(args.steps, args.state or "visible", args.timeout)
			return nil
		end,
		assert = function(args)
			return Matchers.check(args)
		end,
		-- Not "assert": the server compares the outline with the snapshot file, so a mismatch comes back.
		screenSnapshot = function(args)
			return Matchers.check(args)
		end,
		query = function(args)
			return Reads.read(args.query, args.steps, args.params or {})
		end,
		press = function(args)
			Input.press(args.key)
			return nil
		end,
		hold = function(args)
			Input.hold(args.key, args.seconds)
			return nil
		end,
		keyDown = function(args)
			Input.key(Input.keyCode(args.key), true)
			return nil
		end,
		keyUp = function(args)
			Input.key(Input.keyCode(args.key), false)
			return nil
		end,
		type = function(args)
			Input.text(args.text)
			return nil
		end,
		mouseMove = function(args)
			Input.move(args.point)
			return nil
		end,
		mouseClick = function(args)
			Input.click(args.point, args.button, args.count)
			return nil
		end,
		wheel = function(args)
			Input.wheel(args.point, args.delta)
			return nil
		end,
		snapshot = function()
			return Snapshot.capture()
		end,
		-- Perf budgets: start measuring afresh (a test's start), or what was measured (its end).
		budgets = function(args)
			if args.reset then
				Budgets.reset()
				return nil
			end
			return Budgets.read()
		end,
		moveTo = function(args)
			World.moveTo(args.target, args.timeout)
			return nil
		end,
		triggerPrompt = function(args)
			World.triggerPrompt(args.prompt, args.timeout)
			return nil
		end,
		clickPart = function(args)
			World.clickPart(args.part, args.button)
			return nil
		end,
		call = function(args)
			-- Loading the spec registers its client functions.
			local _ = require(findSpec(root, args.spec)) :: any
			local fn = Spec.findClientFunction(args.name)
			assert(fn, `no client function {string.format("%q", args.name)} in {table.concat(args.spec, "/")}`)
			return table.pack(fn(table.unpack(args.params, 1, args.params.n)))
		end,
		fireServer = function(args)
			local remote = Network.find(args.remote) :: RemoteEvent
			remote:FireServer(table.unpack(args.args, 1, args.args.n))
			return nil
		end,
		invokeServer = function(args)
			local remote = Network.find(args.remote, "RemoteFunction") :: RemoteFunction
			return table.pack(remote:InvokeServer(table.unpack(args.args, 1, args.args.n)))
		end,
		remoteEvents = function(args)
			local network = state.network
			if not network then
				error("remote events are not recorded in this spec (recordRemotes = false)", 0)
			end
			return Network.filter(network.events, args.since, args.name)
		end,
		-- `playthrough survey`: the ScreenGuis this player has once the game has built them.
		-- session:expectNoLeaks: this client's instances, by parent and class.
		census = function()
			return Leaks.census(game)
		end,
		survey = function()
			local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
			Survey.settle(playerGui, 1, 10)
			return Survey.screen(playerGui)
		end,
		-- What this client's instrumented code counted (a run with --coverage).
		coverage = function()
			-- selene: allow(global_usage) -- instrumented code counts into _G, shared by every script
			return Protocol.encodeCoverage((_G :: any)[Protocol.COVERAGE_GLOBAL] or {})
		end,
		leave = function()
			assert(StudioTestService:CanLeaveTest(), "this client cannot leave the test right now")
			task.defer(function()
				StudioTestService:LeaveTest()
			end)
			return nil
		end,
	}
end

return Commands
