-- A spec written for Jest-Lua, unchanged: it requires JestGlobals and returns nothing. In the
-- integration place, JestGlobals is Playthrough's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require("../../../DevPackages/JestGlobals")
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest

describe("the demo's remotes", function()
	local remotes

	JestGlobals.beforeEach(function()
		remotes = ReplicatedStorage:WaitForChild("DemoRemotes", 5)
	end)

	it.each({ { "Collect", "RemoteEvent" }, { "Collected", "RemoteEvent" }, { "GetCoins", "RemoteFunction" } })(
		"has %s, a %s",
		function(name, className)
			expect(remotes:FindFirstChild(name).ClassName).toBe(className)
		end
	)

	it("calls a mock from a real engine signal", function()
		local mock, listener = jest.fn()
		local signal = Instance.new("BindableEvent")
		signal.Event:Connect(listener)
		signal:Fire("ping")
		task.wait() -- deferred signals run their handlers at the next resumption point
		expect(mock).toHaveBeenCalledWith("ping")
		signal:Destroy()
	end)
end)
