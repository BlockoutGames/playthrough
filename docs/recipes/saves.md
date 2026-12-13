# Test saves and returning players

Lost progress is the bug players forgive least. Studio's test place cannot reach your
DataStores, so Playthrough gives each session in-memory stores you seed from the spec. Nothing
touches your live keys.

## 1. Let the game use the test stores

The game picks the store service once, where it opens its stores. In a test build
`ReplicatedStorage.Playthrough` exists; live, it does not:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local testing = ReplicatedStorage:FindFirstChild("Playthrough")
local DataStoreService = if testing
	then require(testing:WaitForChild("DataStores")) :: any
	else game:GetService("DataStoreService")
local saves = DataStoreService:GetDataStore("PlayerData")
```

Using ProfileStore? See [Packages](../guide/packages.md#profilestore-and-datastores).

## 2. A returning player

Seed the save under the key your game uses. In a Studio test, player `n` is `Player{n}` with
`UserId` `-n`:

```luau
--!strict
local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({
	clients = 1,
	dataStores = { PlayerData = { ["Player_-1"] = { coins = 500, level = 7 } } },
}, function()
	test("a returning player starts where they left off", function(session)
		local alice = session:client(1)
		expect(alice:getByTestId("coins")).toHaveText("Coins: 500")
		expect(alice:getByTestId("level")).toHaveText("Level 7")
	end)
end)
```

## 3. A first-time player

A spec with no `dataStores` starts every key empty. Check the defaults a new player gets:

```luau
return Playthrough.spec({ clients = 1 }, function()
	test("a new player gets the starter kit", function(session)
		expect(session:client(1):getByTestId("coins")).toHaveText("Coins: 100")
	end)
end)
```

## 4. Progress is saved when the player leaves

`client:leave()` disconnects a player and waits until the server sees it, so the game's
`PlayerRemoving` handler runs. Then read the store the game wrote to:

```luau
test("coins earned are saved on leave", function(session)
	local alice = session:client(1)
	alice:getByTestId("collect"):click()
	alice:leave()
	expect.poll(function()
		return session:dataStore("PlayerData"):GetAsync("Player_-1")
	end).toMatchObject({ coins = 501 })
end)
```

`expect.poll` retries until the save lands, so the test does not depend on how long the save
takes.

## 5. Old saves still load

When you change the save's shape, seed the old shape and check it loads into the new one:

```luau
return Playthrough.spec({
	clients = 1,
	-- the shape before inventories were added
	dataStores = { PlayerData = { ["Player_-1"] = { coins = 50 } } },
}, function()
	test("a save from before inventories still loads", function(session)
		local alice = session:client(1)
		expect(alice:getByTestId("coins")).toHaveText("Coins: 50")
		expect(alice:getByRole("button", { name = "Inventory" })).toBeVisible()
	end)
end)
```

Keep one spec like this for each shape your players may still have saved.

## Saves outside a player

Leaderboards and other shared stores work the same way. Seed them by name, and read them in a
test with `session:dataStore(name)` or, for an ordered store,
`Playthrough.dataStores():GetOrderedDataStore(name)`.

A spec file's saves carry over from test to test, as they would live. Each spec file starts again
from its `dataStores`.

## See also

- [Saves](../reference/api/remotes.md#saves): the store methods, and what is not there yet.
- [Ordered stores](../reference/api/remotes.md#ordered-stores), for leaderboards.
