# Testing with the packages games use

Playthrough has no dependencies and needs no adapter for your packages: a test runs on the
server of a real session, so it can require your modules and use them as the game does. This
page shows the patterns for the common ones.

## Charm and CharmSync

A Charm atom is a function that returns its value, so it can be handed straight to
`expect.poll` or read inside `session:waitFor`:

```luau
local CoinsAtom = require(ServerScriptService.State.Coins)

test("collecting a coin adds one", function(session)
	session:client(1):getByTestId("collect"):click()
	expect.poll(function()
		return CoinsAtom()[session:client(1).player.UserId]
	end).toBe(1)
end)
```

To read what CharmSync replicated to a player, read the client's atom in a client function:

```luau
local clientCoins = Playthrough.clientFunction("clientCoins", function(): number
	return require(ReplicatedStorage.ClientState).coins()
end)

-- in a test:
expect.poll(function()
	return alice:call(clientCoins)
end).toBe(1)
```

## Promise

`promise:timeout(seconds):expect()` yields until the promise resolves and throws if it rejects
or runs out of time, so a test fails with the reason:

```luau
local profile = DataService.load(player):timeout(5):expect() -- your module that returns a Promise
expect(profile.Data.coins).toBe(0)
```

To check a rejection, catch it with `expect(fn).toThrow(message)`.

## ProfileStore and DataStores

The test place is a local file with no universe, so Studio's DataStores are not available to it.
A game that uses DataStores itself swaps in Playthrough's in-memory stores in a test build
([Saves](../reference/api/remotes.md#saves)). ProfileStore talks to DataStoreService on its own, so use
`ProfileStore.Mock` while testing: its data lives in memory and is gone when the session ends,
so every spec file starts from empty saves and nothing reaches the live keys.

To start a player from a spec's `dataStores` save, copy it into the mock profile once it loads:

```luau
local Store = ProfileStore.New("PlayerData", TEMPLATE)
local store = if RunService:IsStudio() then Store.Mock else Store
local testing = ReplicatedStorage:FindFirstChild("Playthrough")

local function load(player: Player)
	local key = `Player_{player.UserId}`
	local profile = store:StartSessionAsync(key, { Cancel = function()
		return player.Parent ~= Players
	end })
	if profile and testing then
		local seed = require(testing.DataStores):GetDataStore("PlayerData"):GetAsync(key)
		if seed then
			profile.Data = seed
			profile:Reconcile() -- fills in what the seed left out from TEMPLATE
		end
	end
	return profile
end
```

```luau
return Playthrough.spec({ dataStores = { PlayerData = { ["Player_-1"] = { Coins = 500 } } } }, function()
	-- ...
end)
```

## Remotes (Remo and others)

Playthrough records remote events by instance (`session:remoteEvents()`), whichever library made
them. Call `session:remoteEvents()` with no name once to see the names your library gives its
remotes, then wait on one by name with `session:waitForRemoteEvent(name)`.

## Interfaces (Fusion, React, plain instances)

Locators read the instances a library builds, so they work with any of them. Prefer
`getByRole` and `getByText`; where text repeats or is translated, give the element a `TestId`
attribute with your library's way of setting attributes, and find it with `getByTestId`.
