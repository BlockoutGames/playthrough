--!strict
-- The services contract: what the built-in stand-ins of a unit-spec stage promise about Roblox's
-- services (packages/backstage/src/builtins): bindables, remotes fired from the server,
-- HttpService's JSON and GUIDs, CollectionService's tags, TweenService's end values and
-- RunService's answers on a server. Written against an engine adapter, so the same checks run on a
-- stage (tests/backstage/contracts.spec.luau) and on the real engine (tests/integration/contracts). Each check settles
-- with advance.

export type Engine = { game: any, Instance: any, advance: (seconds: number) -> () }

local SETTLE = 1 / 30

return function(test: any, expect: any, engine: () -> Engine)
	local function scene(): (Engine, any)
		local e = engine()
		local folder = e.Instance.new("Folder")
		folder.Name = "Contract"
		folder.Parent = e.game:GetService("Workspace")
		return e, folder
	end

	test("Bindables: Fire reaches Event with its arguments, Invoke returns what OnInvoke returns", function()
		local e, folder = scene()
		local event = e.Instance.new("BindableEvent", folder)
		local heard = {}
		event.Event:Connect(function(...: any)
			heard = { ... }
		end)
		event:Fire("coins", 5)
		e.advance(SETTLE)
		expect(heard).toEqual({ "coins", 5 })
		local fn = e.Instance.new("BindableFunction", folder)
		fn.OnInvoke = function(value: number)
			return value * 2
		end
		expect(fn:Invoke(21)).toBe(42)
		folder:Destroy()
	end)

	test("Remotes: the server fires to clients, and FireServer is refused there", function()
		local e, folder = scene()
		local remote = e.Instance.new("RemoteEvent", folder)
		remote:FireAllClients("hello")
		expect(function()
			remote:FireServer("hello")
		end).toThrow("FireServer can only be called from the client")
		folder:Destroy()
	end)

	test("HttpService: JSON round-trips, a mixed table is refused, GUIDs have their shape", function()
		local e = engine()
		local http = e.game:GetService("HttpService")
		local value = { name = "Ada", scores = { 3, 1, 2 } }
		expect(http:JSONDecode(http:JSONEncode(value))).toEqual(value)
		-- An array stops at its first nil, and keys beside it are dropped.
		-- selene: allow(mixed_table) -- the point of the check
		expect(http:JSONEncode({ 1, key = 2 })).toBe("[1]")
		expect(http:JSONEncode({ [1] = 1, [3] = 3 })).toBe("[1]")
		-- What JSON cannot hold (functions, Instances, datatypes) is written as null.
		expect(http:JSONEncode({ f = print })).toBe('{"f":null}')
		expect(http:JSONEncode({ e.game, Vector3.one })).toBe("[null,null]")
		expect(function()
			http:JSONDecode("{")
		end).toThrow("Can't parse JSON")
		local hex = "%x%x%x%x"
		expect(string.match(http:GenerateGUID(false), `^{hex}{hex}%-{hex}%-{hex}%-{hex}%-{hex}{hex}{hex}$`)).never.toBeNil()
		expect(string.match(http:GenerateGUID(), "^{.+}$")).never.toBeNil()
	end)

	test("CollectionService: tags in the game are found and announced, coming and going", function()
		local e, folder = scene()
		local tags = e.game:GetService("CollectionService")
		local tag = `Contract{math.random(1, 1e6)}`
		local added, removed = {}, {}
		tags:GetInstanceAddedSignal(tag):Connect(function(instance: any)
			table.insert(added, instance)
		end)
		tags:GetInstanceRemovedSignal(tag):Connect(function(instance: any)
			table.insert(removed, instance)
		end)
		local tagged = e.Instance.new("Part", folder)
		tags:AddTag(tagged, tag)
		local outside = e.Instance.new("Part")
		outside:AddTag(tag)
		e.advance(SETTLE)
		expect(tags:GetTagged(tag)).toEqual({ tagged })
		expect(added).toEqual({ tagged })
		expect(tags:HasTag(tagged, tag)).toBe(true)
		expect(tags:GetTags(tagged)).toEqual({ tag })
		expect(table.find(tags:GetAllTags(), tag)).never.toBeNil()
		outside.Parent = folder
		tags:RemoveTag(tagged, tag)
		e.advance(SETTLE)
		expect(added).toEqual({ tagged, outside })
		expect(removed).toEqual({ tagged })
		folder:Destroy()
		e.advance(SETTLE)
		expect(removed).toEqual({ tagged, outside })
	end)

	test("RunService: a server is the server, not a client, and running", function()
		local run = engine().game:GetService("RunService")
		expect(run:IsServer()).toBe(true)
		expect(run:IsClient()).toBe(false)
		expect(run:IsRunning()).toBe(true)
	end)

	test("TweenService: a played tween ends at its goals and fires Completed", function()
		local e, folder = scene()
		local part = e.Instance.new("Part", folder)
		local tween = e.game:GetService("TweenService"):Create(part, TweenInfo.new(0.1), { Transparency = 1 })
		local completed = {}
		tween.Completed:Connect(function(state: any)
			table.insert(completed, state)
		end)
		tween:Play()
		e.advance(0.3)
		expect(part.Transparency).toBe(1)
		-- Play on a playing tween goes on from where it is, not from the start.
		local again = e.game:GetService("TweenService"):Create(part, TweenInfo.new(0.4), { Transparency = 0 })
		again:Play()
		e.advance(0.2)
		again:Play()
		e.advance(0.3)
		expect(again.PlaybackState).toBe(Enum.PlaybackState.Completed)
		expect(tween.PlaybackState).toBe(Enum.PlaybackState.Completed)
		expect(completed).toEqual({ Enum.PlaybackState.Completed })
		folder:Destroy()
	end)
end
