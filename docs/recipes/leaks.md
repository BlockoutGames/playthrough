# Hunt down leaks

A leak is something a game makes over and over and never cleans up: a frame added to a list each
time a menu opens, a part dropped each time a round ends, a clone that nobody destroys. Each one
is small, so a short play test never shows it. After an hour on a server, the game crawls.

`session:expectNoLeaks` repeats an action and checks whether the instance count keeps growing,
on the server and on every client.

## 1. Pick an action that should leave nothing behind

Good candidates are things a player does many times in one visit, and that should end where they
started:

- open and close a menu, a shop or an inventory
- equip and unequip a tool
- start and finish a round
- join and leave a team, a party or a queue
- respawn

## 2. Wrap it

```luau
--!strict
local Playthrough = require("../DevPackages/Playthrough")
local test = Playthrough.test

return Playthrough.spec({ clients = 1 }, function()
	test("the shop does not leak", function(session)
		local player = session:client(1)
		session:expectNoLeaks(function()
			player:getByRole("button", { name = "Shop" }):click()
			player:getByTestId("close-shop"):click()
		end)
	end)
end)
```

It runs the action twice to warm up (first-time setup and caches are not leaks), counts every
instance, runs it ten more times, and counts again. A side that grew by at least one instance per
round fails the test.

## 3. Read the failure

The message names the side and the places that grew most:

```text
leak: instances kept growing
  client 1: 10 more instances after 10 rounds
    Players.Player1.PlayerGui.Shop.List › Frame +10
```

That reads: each time the shop opened, one more `Frame` was left in `Shop.List`. The usual causes:

- **Children added on open, never cleared on close.** Destroy the old entries before adding new
  ones, or build the list once and update it.
- **A `Clone()` whose result is kept nowhere and destroyed never.** Give it a parent you clean
  up, or `Debris:AddItem` it.
- **Effects parented to `workspace` that outlive their use.** Destroy them when the effect ends.

## 4. Tune it for slow cleanup

`Debris`, tweens and fades take time. The check waits a second before each count; raise `settle`
if your cleanup takes longer. More `rounds` make a slow leak stand out from noise:

```luau
session:expectNoLeaks(endRound, { rounds = 20, settle = 3 })
```

## What it cannot see

It counts instances, not memory. A leak made only of Lua tables, or of connections that are never
disconnected, does not add instances, so it is not found. In an integration spec there are no
clients, so only the server is counted.

## See also

- [Leaks](../reference/api/expect.md#leaks) in the assertions reference.
- [Perf budgets](../reference/api/expect.md#perf-budgets), for frame time and memory limits.
