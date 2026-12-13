# API reference

Everything a spec can use. For how to use it well, read [Writing tests](writing-tests.md).

```luau
local Playthrough = require("../../DevPackages/Playthrough") -- from a spec in tests/e2e/
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe
```

## `Playthrough`

| Member                                   | Does                                                                  |
| ---------------------------------------- | --------------------------------------------------------------------- |
| `Playthrough.spec(options?, body)`       | Declares a spec file. `body` registers tests; it runs on the server.  |
| `Playthrough.test`                       | Registers tests and hooks (below).                                    |
| `Playthrough.describe`                   | Groups tests ([below](#describe)). The same function as `test.describe`. |
| `Playthrough.expect`                     | Assertions (below).                                                   |
| `Playthrough.jest`                       | `fn`, `spyOn` and the other mock helpers ([Mocks](#mocks)); Jest-Lua specs get it as the global `jest`. |
| `Playthrough.timers`                     | Fake timers for unit specs ([Fake timers](#fake-timers)).             |
| `Playthrough.dataStores()`               | The session's in-memory DataStoreService on the server ([Saves](#saves)). |
| `Playthrough.clientFunction(name, fn)`   | Declares code a test can run on one client with `client:call`. Call it at the top level of the spec module; `name` is unique across the session. |
| `Playthrough.version`                    | The runtime's version, such as `"0.1.0"`.                             |

### Types

A test's `session` is typed, so luau-lsp completes `session:client(1):getByTestId("x"):click()`
and, in `--!strict`, marks a misspelled method (`Type 'Locator' does not have key 'clik'`). The
types are exported for your own helpers:

| Type                         | Is                                                                     |
| ---------------------------- | ---------------------------------------------------------------------- |
| `Playthrough.Session`        | What each test and hook receives ([Session](#session)).                |
| `Playthrough.ClientHandle`   | A player, `session:client(n)` ([Client](#client)).                     |
| `Playthrough.Locator`        | Elements on one player's screen ([Locator](#locator)).                 |
| `Playthrough.RecordedEvent`  | A remote event, as `remoteEvents` and `waitForRemoteEvent` return it.  |
| `Playthrough.Expectation`    | What `expect(value)` returns.                                          |
| `Playthrough.Options`        | A spec's options.                                                      |

```luau
local function openShop(player: Playthrough.ClientHandle): Playthrough.Locator
	player:getByTestId("open-shop"):click()
	return player:getByTestId("shop")
end
```

A test of `test.extend` receives its fixtures beside the session's members, so its argument is
untyped. `expect`'s matchers complete, but an unknown one is not an error: custom matchers
(`expect.extend`) are called by name.

### Spec options

| Option          | Default | Meaning                                                                       |
| --------------- | ------- | ----------------------------------------------------------------------------- |
| `clients`       | `1`     | Players in the session at the start, 0 to 8. `0` runs the server alone ([Server-only sessions](writing-tests.md#server-only-sessions)). |
| `timeout`       | `30`    | Seconds each test (and each hook) may take.                                   |
| `actionTimeout` | `5`     | Seconds an action waits for its element, and a locator assertion retries.     |
| `failOnErrors`  | `false` | Fail a test when the game logs an error while it runs (Roblox's own are ignored). |
| `showChat`      | `false` | Keep Roblox's chat window and bar on screen. Hidden by default: they cover the top-left corner. |
| `network`       | none    | Simulated latency, jitter and loss: `"3G"`, or `{ latency, jitter, loss }` ([Network conditions](#network-conditions)). |
| `trace`         | `false` | Keep each failed test's commands and the screen after each ([Traces](cli.md#traces)). |
| `recordRemotes` | `true`  | Record remote events for `remoteEvents` and `waitForRemoteEvent` ([Remote events](#remote-events)). |
| `dataStores`    | none    | Saves the players start from: `{ [store] = { [key] = value } }` ([Saves](#saves)). |
| `budgets`       | none    | Perf budgets checked on every client through each test: `{ frameTime = ms, memory = MB, dataSent = KB/s }` ([Perf budgets](#perf-budgets)). |

## `test`

| Call                                   | Does                                                         |
| -------------------------------------- | ------------------------------------------------------------ |
| `test(name, fn)`                       | A test. `fn(session)` runs on the server.                    |
| `test(name, { timeout = 60 }, fn)`     | A test with its own timeout in seconds.                      |
| `test.only(name, fn)`                  | Runs only the `only` tests of this file.                     |
| `test.skip(name, fn)`                  | Reported as skipped, not run.                                |
| `test.beforeAll(fn)` / `test.afterAll(fn)` | Once, before the first test of its block and after the last. |
| `test.beforeEach(fn)` / `test.afterEach(fn)` | Around every test in its block. `afterEach` runs even when the test failed. |
| `test.extend(fixtures)`                | A `test` whose tests also receive these fixtures ([Fixtures](#fixtures)). |

A test's full name is its `describe` blocks' names and its own, joined by ` › `
(`"shop › buying › takes the coins"`); full names are unique within a file, and `--grep`
matches them.

## `describe`

```luau
describe("shop", function()
    test.beforeEach(function(session)
        session:client(1):getByTestId("open-shop"):click()
    end)

    test("lists the items", function(session) ... end)

    describe("buying", function()
        test("takes the coins", function(session) ... end)
    end)
end)
```

| Call                          | Does                                                                 |
| ----------------------------- | -------------------------------------------------------------------- |
| `describe(name, body)`        | A block. Hooks registered in `body` apply to the tests inside it, nested blocks included. |
| `describe.only(name, body)`   | Runs only this block (and other `only` blocks and tests) in the file. |
| `describe.skip(name, body)`   | Skips every test inside, `only` ones included.                       |

Order: `beforeAll` runs when the first selected test of its block is reached and `afterAll`
after its last; `beforeEach` hooks run outer to inner before each test, `afterEach` inner to
outer after it. A block with no selected test runs none of its hooks. When a `beforeAll` fails,
every test in its block fails with that error and the rest of the file still runs.

## Fixtures

`test.extend(fixtures)` returns a `test` whose tests receive values set up for them and torn
down after them. A fixture is a function `(use, context)`: it sets up a value, hands it to the
test with `use(value)`, and tears it down when `use` returns. That is after the test and its
`afterEach` hooks, even when the test failed.

```luau
local shopTest = Playthrough.test.extend({
	coins = function(use)
		use(500)
	end,
	shop = function(use, context)
		local shop = Shop.new({ coins = context.coins })
		use(shop)
		shop:Destroy()
	end,
})

shopTest("buys a sword", function(context)
	local shop = context.shop
	shop:buy("sword")
	expect(shop.coins).toBe(400)
end)
```

- Every fixture the test's `extend` chain declares is set up before each of its tests, before
  the `beforeEach` hooks, whether the test reads it or not. A plain `test` sets up none.
- A test receives one table: its fixtures and, in an end-to-end spec, the session's members
  beside them (`context:client(1)` is `session:client(1)`). Its `beforeEach` and `afterEach`
  hooks receive the same table.
- Setup may wait, as a session command does: each fixture runs on its own thread until it calls
  `use`, and the next starts after that.
- Order: the fixtures of `test.extend` first, then those a later `.extend` adds; within one
  `extend`, by name. A fixture reads the ones it needs from its own `context`. Teardown goes in
  reverse: a fixture comes down before the ones it read.
- `shopTest.extend({ ... })` adds more, and replaces a fixture of the same name. An extended
  test has `skip`, `only`, `describe` and the four hooks, as `test` does.
- A fixture that fails, or returns without calling `use`, fails the test with its name:
  `fixture "shop" failed: ...`. So do two fixtures that read each other.

A fixture that reads one set up after it starts that one there and then. Luau cannot wait inside a
table read, so that one must reach `use` without waiting. One that waits goes in an earlier
`extend`, so it is ready first:

```luau
local playerTest = Playthrough.test.extend({
	player = function(use, session)
		local player = session:client(1)
		player:getByTestId("tutorial-skip"):click()
		use(player)
	end,
})

local shopTest = playerTest.extend({
	shopOpen = function(use, context)
		context.player:getByRole("button", { name = "Shop" }):click()
		use(context.player)
		context.player:press("Escape")
	end,
})

shopTest("buys a sword", function(context)
	context.shopOpen:getByText("Sword"):click()
end)
```

## Fake timers

In a unit spec, `Playthrough.timers` takes over time for the modules the spec requires:
`task.delay`, `task.wait`, `task.defer`, `os.clock` and `os.time` follow a clock the test moves,
so code that waits runs at once. Times are seconds. Every test starts with real time.

| Call                            | Does                                                            |
| ------------------------------- | --------------------------------------------------------------- |
| `timers.useFake()`              | Starts fake time.                                               |
| `timers.useReal()`              | Back to real time; timers still pending are dropped.            |
| `timers.advance(seconds)`       | Moves the clock on, running each timer that falls due, in order. |
| `timers.runAll()`               | Runs timers until none are left, those they schedule included.  |
| `timers.runOnlyPending()`       | Runs the timers pending now, not the ones they schedule.        |
| `timers.pending()`              | How many timers are waiting.                                    |
| `timers.setSystemTime(seconds)` | What `os.time()` returns from now on.                           |

```luau
local timers = Playthrough.timers

test("the ability recharges after five seconds", function()
	timers.useFake()
	local cooldown = Cooldown.new(5)
	cooldown:use()
	timers.advance(4.9)
	expect(cooldown.ready).toBe(false)
	timers.advance(0.1)
	expect(cooldown.ready).toBe(true)
end)
```

`playthrough test` gives every module except the runtime's own a `task` and an `os` that check
the fake clock, so Playthrough's timeouts keep real time. A `task.wait` in the test itself waits
until the clock moves: start the code that waits with `task.spawn`, then advance. In Studio the
engine's own `task` is used, so fake timers are for unit specs. Jest-Lua specs have
`jest.useFakeTimers()` and the rest, in milliseconds ([Jest-Lua](jest.md)).

## Property-based tests

`Playthrough.check(gens, fn, options?)` calls `fn` with values from `gens`, 100 times by default,
from small values to larger ones. When a call fails, it tries smaller values until none fails,
and fails the test with the smallest input and the seed that repeats the run. Pure Luau, so it
works at every level.

```luau
local check, gen = Playthrough.check, Playthrough.gen

test("sorting keeps every item", function()
	check({ gen.array(gen.integer(-100, 100)) }, function(list)
		expect(#Inventory.sort(list)).toBe(#list)
	end)
end)
```

```text
property failed after 37 cases (repeat it with seed = 81231): smallest failing input: { -1, 0 }
expected 1 to be 2
```

| Generator                     | Makes                                              | Shrinks toward          |
| ----------------------------- | -------------------------------------------------- | ----------------------- |
| `gen.integer(min?, max?)`     | Whole numbers, -1000 to 1000 by default             | 0, or the nearest bound |
| `gen.number(min?, max?)`      | Numbers, -1000 to 1000 by default                   | 0, then whole numbers   |
| `gen.boolean()`               | `true` or `false`                                   | `false`                 |
| `gen.string(maxLength?)`      | Letters, digits, spaces and `_-!?`, up to 20 long   | shorter, then earlier letters |
| `gen.oneOf(...)`              | One of the values given                             | the first value         |
| `gen.array(gen, maxLength?)`  | Arrays up to 20 long                                | shorter, then smaller items |
| `gen.record({ key = gen })`   | Tables with a value for each key                    | each value              |

`options.runs` sets how many calls (default 100); `options.seed` repeats a failed run exactly.
Without a seed each run draws new inputs, so a property keeps looking for new failures.

## Session

The value every test and hook receives.

| Member                                      | Does                                                                   |
| ------------------------------------------- | ---------------------------------------------------------------------- |
| `session:client(n)`                         | Player `n`, a [client](#client). Errors when there is no such player.  |
| `session:addClients(count)`                 | Adds players to the running session, waits until they are ready, returns their clients. |
| `session:waitFor(check, { timeout?, message? })` | Calls `check()` every frame until it returns a truthy value, and returns that value. |
| `session:step(name, fn)`                    | Runs `fn` as a named step, listed with its time when the test fails.   |
| `session:remoteEvents(name?)`               | The remote events clients sent the server during this test, of one remote or all. |
| `session:waitForRemoteEvent(name, { timeout? })` | The first event of that remote this test, then the next one on each later call. |
| `session:dataStore(name, scope?)`           | A store of the session's in-memory DataStores, the one the game saves to ([Saves](#saves)). |

## Client

One player. Methods that touch the screen send a command to that player's client and wait for
the answer.

| Member                                            | Does                                                            |
| ------------------------------------------------- | --------------------------------------------------------------- |
| `client.player`                                   | The `Player`, on the server.                                    |
| `client.index`                                    | Its number in the session.                                      |
| `client:getByText(text, { exact?, pattern? })`    | A [locator](#locator) over the whole screen.                    |
| `client:getByRole(role, { name?, exact?, pattern? })` | Roles: `button`, `textbox`, `text`, `image`, `list`, `frame`, `video`, `viewport`. |
| `client:getByTestId(id)`                          | Elements whose `TestId` attribute is `id`.                      |
| `client:getByName(name)`                          | Elements whose `Name` is `name`.                                |
| `client:locator(selector)`                        | Roblox selector syntax, as `Instance:QueryDescendants`.         |
| `client:screen()`                                 | A locator for the whole screen, to chain from.                  |
| `client:press(keys)`                              | Presses a key or a chord: `"E"`, `"Return"`, `"Shift+E"`, `"Ctrl+A"`. |
| `client:keyDown(key)` / `client:keyUp(key)`       | Holds or releases one key.                                      |
| `client:hold(key, seconds)`                       | Holds a key for a time.                                         |
| `client:type(text)`                               | Types into whatever has focus.                                  |
| `client:mouseMove(point)`                         | Moves the pointer to a `Vector2` in GUI coordinates (`AbsolutePosition`'s). |
| `client:mouseClick(point, { button?, count? })`   | Clicks at a point.                                              |
| `client:wheel(point, delta)`                      | Turns the mouse wheel at a point.                               |
| `client:moveTo(target, { timeout? })`             | Walks the character to a `Vector3`, part, model or attachment ([The world](#the-world)). |
| `client:triggerPrompt(prompt, { timeout? })`      | Holds a `ProximityPrompt` as its key would, once the character is in reach. |
| `client:clickPart(part, { button? })`             | Clicks a part where the camera shows it, as the mouse would.    |
| `client:snapshot()`                               | The screen as text, as shown in failure reports.                |
| `client:call(clientFunction, ...)`                | Runs a client function on this player and returns its results.  |
| `client:leave()`                                  | Disconnects the player and waits until the server sees it.      |
| `client:fireServer(remote, ...)`                  | Fires a `RemoteEvent` from this player, as a modified client could. |
| `client:invokeServer(remote, ...)`                | Invokes a `RemoteFunction` from this player and returns the server's answer. |
| `client:remoteEvents(name?)`                      | The remote events the server sent this player during this test. |

Key names are `Enum.KeyCode` names (`"Return"`, `"LeftShift"`, `"F"`), single characters, or the
aliases `ctrl`, `control`, `shift`, `alt`, `enter`, `space` and `esc`. Roblox does not let tests
press keys bound to its own menus.

## The world

Three actions play the game outside its interface, with real input on the player's client. Each
refuses with the reason a player could not do it either.

| Action          | Does                                                                         | Refuses when                                          |
| --------------- | ---------------------------------------------------------------------------- | ----------------------------------------------------- |
| `moveTo`        | `Humanoid:MoveTo` on the client until the character is within 2 studs (of a part's or model's box, since a solid part stops it at its side). Default timeout 15 s. | It has not arrived in time: says how far it got.      |
| `triggerPrompt` | Waits until the prompt is enabled and in `MaxActivationDistance`, holds it for its `HoldDuration`, then waits for `Triggered`. | Out of reach (says how far), disabled, or it did not trigger. |
| `clickPart`     | A mouse click at the part's centre on screen: `ClickDetector`s and anything reading the mouse respond. | The part is off screen, or behind another part.       |

```luau
local kiosk = workspace.Shop.Kiosk

test("a player opens the shop at its kiosk", function(session)
	local player = session:client(1)
	player:moveTo(kiosk)
	player:triggerPrompt(kiosk.Prompt)
	expect(player:getByText("Shop")).toBeVisible()
end)
```

Parts and prompts are passed from the server, so they must replicate to the client (anything in
`Workspace` does, unless streaming has not sent it yet). To teleport instead of walk, move the
character on the server: `player.player.Character:PivotTo(cframe)`.

### Interfaces in the world

Elements of a `SurfaceGui` (on a part's face) or a `BillboardGui` (floating over a part) are found
by the same locators and take the same actions and assertions as any other. A click lands where
the element shows on the screen, through the camera. They are refused when a player could not
click them either: on a face turned away from the camera, off screen, farther than the
billboard's `MaxDistance`, or behind a part (unless the billboard is `AlwaysOnTop`).

Roblox only sends clicks to these interfaces when they are in `PlayerGui` with an `Adornee`
(not parented to the part in `Workspace`); Playthrough looks for them in `PlayerGui` too.

## Network conditions

`network` in a spec's options runs its session through Studio's network simulator, so a test sees
the game as a player on that connection does: a click's result arriving late, a remote's answer
taking a third of a second.

| Value                                   | Round trip, roughly | Loss       |
| --------------------------------------- | ------------------- | ---------- |
| `"LAN"`                                 | 16 ms               | none       |
| `"Wired"`                               | 50 ms               | none       |
| `"WiFi"`                                | 60 ms               | 0.2–0.3 %  |
| `"4G"`                                  | 100 ms              | 0.4–0.5 %  |
| `"3G"`                                  | 330 ms, uneven      | 0.5 %      |
| `{ latency = 200, jitter = 50, loss = 0.2 }` | twice `latency`, each way the same | as given |

`latency` and `jitter` are milliseconds each way, up to 500; `loss` is a percent, up to 0.5 (Studio
simulates no more). A value out of range fails the spec as it loads instead of being cut.

```luau
return Playthrough.spec({ clients = 1, network = "3G" }, function()
	test("the buy button waits for the server on a slow connection", function(session)
		local player = session:client(1)
		player:getByRole("button", { name = "Buy" }):click()
		expect(player:getByRole("button", { name = "Buy" })).toBeDisabled()
		expect(player:getByText("Sword owned")).toBeVisible()
	end)
end)
```

Studio keeps its simulator settings across restarts, so Playthrough notes yours before a spec and
puts them back after it. If Studio is stopped in between (a timeout), the next run puts them back
before anything else.

## Remote events

Playthrough records every `RemoteEvent` and `UnreliableRemoteEvent` in the game: on the server,
what each client sent; on each client, what the server sent it. A test sees only the events of
its own run. Each event is a table:

| Field    | Is                                                                  |
| -------- | ------------------------------------------------------------------- |
| `remote` | The remote's `Name`.                                                |
| `path`   | Its full name: `"ReplicatedStorage.Remotes.Buy"`.                   |
| `client` | On `session:remoteEvents`, the number of the client that sent it.   |
| `args`   | The arguments, as they arrived.                                     |
| `at`     | Seconds since the test started.                                     |

A remote is named by its `Name`, or by its full path when two share a name.

[Remo](https://github.com/littensy/remo)'s names work as they are: `fireServer("shop.buy", ...)`,
`invokeServer("shop.getItems")`, `waitForRemoteEvent("shop.buy")`. Remo makes one remote for each
it declares, named with its whole dotted name (`shop.buy` for `buy` in the `shop` namespace), all
in one `Configuration` called `container` inside the Remo package; a `.returns()` remote is a
`RemoteFunction`, an `.unreliable()` one an `UnreliableRemoteEvent`. That is Remo's layout as of
its `main` branch; another library that names its remotes the same way works too.

```luau
test("a purchase sends one request, and the server refuses a forged price", function(session)
	local alice = session:client(1)
	alice:getByRole("button", { name = "Buy sword" }):click()
	expect(session:waitForRemoteEvent("Buy").args[1]).toBe("sword")

	-- Play a modified client: fire the remote with arguments the interface never sends.
	alice:fireServer("Buy", "sword", { price = 0 })
	expect(alice:invokeServer("GetCoins")).toBe(100)
end)
```

Roblox hands events fired before anything listens to the first listener, so recording starts
once the players are in (the game's scripts have connected by then), and a remote created later
is watched from a second after it appears. Remote functions are not recorded. Set
`recordRemotes = false` for a spec that measures network traffic itself.

### Exploit testing

`client:fuzzServer(remote, options?)` fires a `RemoteEvent` from that client with hostile
arguments, as an exploiter would, and fails the test when a fire makes the server log an error
or changes what must not change. It returns `{ fired, skipped, findings }`.

The hostile values: `nil`, booleans, `0`, `-1`, `0.5`, `-1e9`, `2^53`, `1e308`, `±math.huge`,
NaN, empty, huge and odd strings, empty, array, dictionary and 40-deep tables, `Vector3`s of NaN
and of `1e9`, and every other player and their character. The list is fixed, so a finding
repeats on every run.

| Option      | Is                                                                                       |
| ----------- | ---------------------------------------------------------------------------------------- |
| `args`      | A valid call, as the interface sends it (`{ "sword", 1 }`). Each argument in turn takes each hostile value. Without it, each value is sent alone. |
| `unchanged` | A function whose result no fire may change, compared before and after each one. By default, the firing player's `leaderstats` values and attributes. `false` checks errors only. |
| `settle`    | Seconds the server gets to act on a fire once it arrives (default `0.1`).               |

```luau
test("the shop refuses whatever a modified client sends", function(session)
	local alice = session:client(1)
	alice:fuzzServer("Buy", { args = { "sword", 1 } })
	alice:fuzzServer("Gift", {
		unchanged = function()
			return session:client(2).player.leaderstats.Coins.Value -- nor may the other player gain
		end,
	})
end)
```

A failure names each fire and what it broke:

```text
Collect trusts a modified client: 21 of 21 fires broke something
  no arguments: changed Coins = 0 → Coins = 1
  nil: changed Coins = 1 → Coins = 2
```

A value Roblox will not carry (too deep, too large) is skipped, not reported. A stat the game
changes on its own, such as time played, needs `unchanged` set to what the remote may not touch.

## Saves

The test place is a local file, so Roblox's DataStores are not available to it. Playthrough
gives each session an in-memory DataStoreService instead, which a spec can seed so its players
start from a given save. Nothing in it reaches your live keys, and it is gone when the session
ends. The game uses it only in a test build, where `ReplicatedStorage.Playthrough` exists:

```luau
local testing = ReplicatedStorage:FindFirstChild("Playthrough")
local DataStoreService = if testing
	then require(testing:WaitForChild("DataStores")) :: any
	else game:GetService("DataStoreService")
local saves = DataStoreService:GetDataStore("PlayerData")
```

The spec gives the saves by store name and key. In a Studio test, player `n` is `Player{n}`
with `UserId` `-n`:

```luau
return Playthrough.spec({
	clients = 2,
	dataStores = { PlayerData = { ["Player_-1"] = { coins = 500 } } },
}, function()
	test("a returning player keeps their coins", function(session)
		local alice = session:client(1)
		expect(alice:getByTestId("coins")).toHaveText("Coins: 500")
		alice:getByTestId("collect"):click()
		expect.poll(function()
			return (session:dataStore("PlayerData"):GetAsync("Player_-1"))
		end).toEqual({ coins = 501 })
	end)
end)
```

Stores have `GetAsync`, `SetAsync`, `UpdateAsync`, `RemoveAsync` and `IncrementAsync`; a value
DataStores would refuse (an Instance, a function) fails the same way. Versions and key listing
are not there yet. A spec file's saves carry over from test to test, as they
would live; each spec file starts again from its `dataStores`. For ProfileStore, see
[Packages](packages.md#profilestore-and-datastores).

### Ordered stores

`GetOrderedDataStore(name, scope?)` gives a store for leaderboards: the same five methods, with
integer values only (anything else fails, naming the key), and
`GetSortedAsync(ascending, pageSize, minValue?, maxValue?)`. It returns Roblox's pages: `IsFinished`,
`GetCurrentPage()` (a list of `{ key = ..., value = ... }`) and `AdvanceToNextPageAsync()` (an
error on the last page). `pageSize` is 1 to 100; `minValue` and `maxValue` are integers, both
inclusive. Equal values come in key order (Roblox does not say how it orders them).

An ordered store is seeded from `dataStores` like any other, and reads and writes the same data
as the plain store of its name: Roblox keeps the two apart, so do not give a plain store and an
ordered one the same name in a test.

```luau
return Playthrough.spec({ dataStores = { Wins = { ["-1"] = 12, ["-2"] = 30 } } }, function()
	test("the leaderboard shows the top player", function(session)
		local wins = Playthrough.dataStores():GetOrderedDataStore("Wins")
		expect(wins:GetSortedAsync(false, 10):GetCurrentPage()[1]).toEqual({ key = "-2", value = 30 })
		expect(session:client(1):getByTestId("leader")).toHaveText("Player2: 30")
	end)
end)
```

## Locator

A description of elements on one player's screen, resolved again each time it is used. Every
method that returns a locator searches inside the current one.

### Narrowing

| Method                                       | Returns                                                          |
| -------------------------------------------- | ---------------------------------------------------------------- |
| `getByText`, `getByRole`, `getByTestId`, `getByName`, `locator` | As on the client, inside this locator.          |
| `nth(n)`                                     | The `n`th match, from 1; `nth(-1)` is the last.                 |
| `first()` / `last()`                         | The first or last match.                                         |
| `filter({ hasText?, hasNotText?, visible? })` | The matches that do, or do not, contain a text, or are visible. |
| `all()`                                      | One locator per current match (resolves now).                    |

### Actions

Each waits until its element is visible, enabled, still and not covered (scrolling it into view
if a `ScrollingFrame` hides it), then acts. Each takes an optional `{ timeout = seconds }`.

| Method                                    | Does                                                                |
| ----------------------------------------- | ------------------------------------------------------------------- |
| `click({ button?, count?, offset? })`     | Clicks its centre (`offset`, a `Vector2`, moves the point). `button`: `"left"`, `"right"`, `"middle"`. |
| `dblclick()` / `rightClick()`             | A double click; a right click.                                      |
| `hover()`                                 | Moves the pointer over it.                                          |
| `fill(text, { submit? })`                 | Focuses a `TextBox`, replaces its text, and presses Enter when `submit` is true. |
| `clear()`                                 | Empties a `TextBox`.                                                |
| `type(text)`                              | Focuses a `TextBox` and types after its current text.              |
| `press(keys)`                             | Focuses it, then presses a key or chord.                            |
| `focus()`                                 | Focuses a `TextBox`, or selects a `GuiObject` for gamepad navigation. |
| `scrollIntoView()`                        | Scrolls every `ScrollingFrame` around it until it shows.           |
| `wheel(delta)`                            | Turns the wheel over it (negative scrolls down).                    |
| `waitFor({ state?, timeout? })`           | Waits until it is `"visible"` (default), `"hidden"`, `"attached"` or `"detached"`. |

### Reading

These read the current state at once, without waiting.

| Method                    | Returns                                                           |
| ------------------------- | ----------------------------------------------------------------- |
| `count()`                 | How many elements match.                                          |
| `isVisible()`             | Whether the single match is visible.                              |
| `isEnabled()`             | Whether the single match is enabled.                              |
| `textContent()`           | Its text (`ContentText` for rich text).                           |
| `allTextContents()`       | The text of every match.                                          |
| `getAttribute(name)`      | An attribute's value.                                             |
| `getProperty(name)`       | A property's value (it must cross the network: no instances).     |
| `boundingBox()`           | `{ x, y, width, height }` in GUI coordinates, or nil when hidden. |

## `expect`

### Values, checked once

`toBe(value)`, `toEqual(table)` (deep, names the first difference), `toBeTruthy()`,
`toBeFalsy()`, `toBeNil()`, `toBeGreaterThan(n)`, `toBeGreaterThanOrEqual(n)`,
`toBeLessThan(n)`, `toBeLessThanOrEqual(n)`, `toBeCloseTo(n, places?)`, `toContain(item)`
(a table item or a substring), `toHaveLength(n)`, `toMatch(pattern)` (a Luau pattern),
`toThrow(part?)`, `toBeDefined()`, `toBeNan()`, `toMatchObject(subset)` (the keys `subset`
names, deeply; others allowed), `toContainEqual(item)`, `toHaveProperty(path, value?)` (a path
such as `"a.b"` or `{ "a", "b" }`). Jest's names work too: `toStrictEqual`, `toBeUndefined`,
`toThrowError`.

### Mocks

`Playthrough.jest.fn(implementation?)` returns a callable mock and a plain function that
records into it (for APIs that refuse a callable table); `Playthrough.jest.spyOn(table, key)`
replaces a function with a mock that calls the original. A mock has `mock.calls`,
`mock.results`, `mockReturnValue`, `mockReturnValueOnce`, `mockImplementation`,
`mockImplementationOnce`, `mockClear`, `mockReset` and `mockRestore`.

`toHaveBeenCalled()`, `toHaveBeenCalledTimes(n)`, `toHaveBeenCalledWith(...)`,
`toHaveBeenLastCalledWith(...)`, `toHaveBeenNthCalledWith(n, ...)` check what a mock recorded.

```luau
local mock, onBuy = Playthrough.jest.fn()
Shop.buy("sword", onBuy)
expect(mock).toHaveBeenCalledWith("sword", expect.any("number"))
```

### Asymmetric matchers

Values that stand for many inside `toEqual`, `toMatchObject` and the call matchers:
`expect.anything()` (not nil), `expect.any("number")` (by `type` or `typeof`),
`expect.stringContaining(text)`, `expect.stringMatching(pattern)`,
`expect.objectContaining(subset)`, `expect.arrayContaining(items)`.

`expect.extend({ toBeEven = function(self, received) return { pass = ..., message = function()
return "..." end } end })` adds a matcher, Jest's way.

### Locators, retried until they pass

Each takes an optional last `{ timeout = seconds }` (default: the spec's `actionTimeout`).

`toBeVisible()`, `toBeHidden()`, `toBeEnabled()`, `toBeDisabled()`, `toBeFocused()`,
`toHaveText(text)` (the whole text, whitespace collapsed), `toContainText(text)`,
`toHaveCount(n)`, `toHaveAttribute(name, value)`, `toHaveProperty(name, value)`,
`toBeAccessible(options?)` ([Accessibility](#accessibility)),
`toMatchScreenSnapshot(name?)` ([Screen snapshots](#screen-snapshots)).

### Inverting, polling and soft

`expect(x).never.toBe(y)` inverts any matcher. `expect.poll(read, { timeout?, interval? })`
calls `read()` until the matcher passes, for server-side values that change soon.

`expect.soft(x)` takes the same matchers, locator ones included, but a failure does not stop the
test: it is recorded, the test goes on, and at its end the test fails with every soft failure
(then the hard one, if any). Use it to check many things about one screen in one run.

```luau
expect.soft(player:getByTestId("coins")).toHaveText("Coins: 0")
expect.soft(player:getByTestId("level")).toHaveText("Level 1")
expect.soft(player.player:GetAttribute("Tutorial")).toBe(true)
```

Matchers are called with a dot: `expect(x).toBe(1)`. A colon also works.

### Snapshots

`expect(value).toMatchSnapshot(hint?)` compares a value with the one saved the first time the
test ran. A spec's snapshots live beside it, in `__snapshots__/<spec>.snap.luau`
(`tests/__snapshots__/Shop.spec.snap.luau` for `tests/Shop.spec.luau`). The file is a module that
returns a table. Each key is the test's full name and a count within the test, as in Jest
(`"shop › lists the items 1"`; with a hint, `"shop › lists the items: price 2"`), and each value
is readable text:

```luau
return {
	["shop › lists the items 1"] = [[
{
	coins = 5,
	items = {
		"sword",
	},
}]],
}
```

Keys are sorted, strings quoted and tables indented; a table inside itself shows as `<cycle>`,
an engine value with its type (`Vector3(1, 2, 3)`), a function as `<function>`. Commit the files
and review their changes as you would code.

- A new snapshot is written when the run ends. In CI (the `CI` environment variable is set) it
  fails instead: run the spec on your machine and commit the file.
- A value that changed fails the test with the lines that differ, `- ` in the snapshot and `+ `
  received. `--update-snapshots` accepts the new values and removes the snapshots of tests that
  are gone.
- The run ends with a line such as `  2 snapshots written, 1 updated`.
- They work in `playthrough test` and `playthrough run`. The Studio plugin does not save them yet.

### Screen snapshots

`expect(locator).toMatchScreenSnapshot(name?)` keeps the element's outline, the text the trace
shows for a screen, in the spec's snapshot file, and compares it on every later run, with the
same rules as `toMatchSnapshot` (written the first time, refused in CI, `--update-snapshots`, a
diff on failure). `name` tells two snapshots in one test apart; a last `{ timeout = seconds }`
works as for other locator matchers. The element must be the only match and visible; the client
waits for its outline to be the saved one before it gives up and shows the diff.

```luau
test("the shop lists what is for sale", function(session)
	local shop = session:client(1):getByTestId("shop")
	expect(shop).toMatchScreenSnapshot()
end)
```

```text
- TextLabel "Coins: 120" #Coins [TestId=shop.coins]
- TextButton "Sword 50" #Sword
- TextButton "Shield 30" #Shield (disabled)
```

The outline has no positions or sizes, so it is the same at every screen size. Each line is an
element that means something (text, a button, a text box, an image, a test id) with its class,
its text, `#Name`, its test id and `(disabled)`; frames without meaning are left out, and hidden
elements too. So that it is the same on every run, siblings are sorted by `LayoutOrder`, then
name, class and text (not by the order the game made them), and GUIDs (`HttpService:GenerateGUID`)
in names and texts read `<guid>`. Text that changes on its own (a timer) changes the snapshot:
snapshot a part of the screen without it.

### Accessibility

`expect(locator).toBeAccessible(options?)` checks the element and everything shown inside it, and
lists every issue with the element's path:

```text
client 1: expect(getByTestId("shop")).toBeAccessible(): after 5s, got 2 issues:
  - Shop > Panel > Hint: text contrast 2.32:1 is under 4.5:1 (#AAAAAA on #FFFFFF)
  - Shop > Panel > Close: touch target 30x20 px is under 44x44 px
```

| Check | Fails when | Option (default) |
| ----- | ---------- | ---------------- |
| Text contrast | The ratio of the text's colour to what is behind it (WCAG 2) is under the threshold. Behind it is its own background and its ancestors', blended down to the nearest opaque one; text over an image or the 3D world is not judged. | `contrast` (`4.5`); `largeContrast` (`3`) for text of 24 px, or 19 px bold |
| Text size | The size text shows at is under the minimum: `TextSize`, or for `TextScaled` the height the engine fitted it to (`TextBounds`). | `minTextSize` (`12`) |
| Cut off text | `TextFits` is false: cut off with `TextTruncate`, or spilling out of its box. | |
| Touch targets | A button (`GuiButton`) is narrower or shorter than the minimum. | `minTouchTarget` (`44`) |

Hidden elements are skipped: `Visible = false` on them or above them, a disabled `ScreenGui`, no
size, or fully transparent text. The element itself must be visible. Options and the timeout
share one table: `toBeAccessible({ minTextSize = 14, timeout = 2 })`; a threshold of `0` turns
its check off. `.never` passes while there is an issue.

Not checked: the colours of images and gradients, rich-text font sizes, `UIScale` (sizes are as
the element sets them), and the lines a wrapped `TextScaled` text takes (it is judged as one line,
so it can read larger than it shows).

## Perf budgets

`expect(fn).toFinishWithin(seconds)` calls `fn` and fails when it took longer, waits included,
at every level, unit specs too:

```luau
expect(function()
	Inventory.sort(bigInventory)
end).toFinishWithin(0.05)
```

A spec's `budgets` option is checked on every client through each test of an end-to-end spec:

```luau
return Playthrough.spec({ budgets = { frameTime = 33, memory = 50, dataSent = 20 } }, function()
	test("opening the shop stays smooth", function(session) ... end)
end)
```

| Budget | Measured on each client from the test's start to its end |
| ------ | --------------------------------------------------------- |
| `frameTime` | Milliseconds: the 95th percentile of the frames' times (`RunService.Heartbeat`), so one hitch does not fail a test; the message also gives the slowest frame and when. |
| `memory` | Megabytes the client's memory (`Stats:GetTotalMemoryUsageMb()`) grew by at its peak. Growth, not the total: a Studio test client's total includes Studio itself. |
| `dataSent` | The highest rate the client sent data at, as `Stats.DataSendKbps` reports it (KB/s). |

A breach fails the test (or adds to its failure) with the value, the client and when:

```text
over budget:
  client 2: frame time 41.2 ms (95th percentile of 180 frames) is over the budget of 33 ms; the slowest frame took 96.4 ms, 1.3s into the test
```

Only the clients in the session when the test starts are measured. Integration and unit specs
take the option and ignore it: they have no clients. Studio runs every client on one machine with
the editor, so set frame-time budgets from what a run on your machine (or CI's) shows, not from a
phone's.

### Leaks

`session:expectNoLeaks(action, options?)` runs `action` twice to warm up, counts the instances on
the server and on every client, runs it `rounds` more times and counts again. A side whose
instances grew by at least one per round fails the test, with the groups that grew most:

```luau
test("the shop does not leak", function(session)
	local player = session:client(1)
	session:expectNoLeaks(function()
		player:getByRole("button", { name = "Shop" }):click()
		player:getByTestId("close-shop"):click()
	end)
end)
```

```text
leak: instances kept growing
  client 1: 10 more instances after 10 rounds
    Players.Player1.PlayerGui.Shop.List › Frame +10
```

| Option   | Is                                                                                 |
| -------- | ---------------------------------------------------------------------------------- |
| `rounds` | Times the action runs between the two counts (default 10).                         |
| `warmup` | Times it runs before the first count, so caches and first-time setup are not counted (default 2). |
| `settle` | Seconds to wait before each count, for `Debris` and fades to finish (default 1).   |

Instances are counted, not memory: a script cannot force a garbage collection, so memory moves
with the collector, while an instance left behind stays. A leak that holds only Lua tables or
connections is not seen. Integration specs have no clients, so only the server is counted.

## Element states

| State         | Means                                                                              |
| ------------- | ---------------------------------------------------------------------------------- |
| **visible**   | `Visible` on it and every `GuiObject` ancestor, its `ScreenGui` enabled, not fully transparent through a `CanvasGroup`, at least partly on screen and inside every clipping ancestor. Elements in `SurfaceGui`s and `BillboardGui`s are not supported yet. |
| **enabled**   | `Interactable` on it and every ancestor, no `Disabled` attribute set to true, and a `TextBox` has `TextEditable`. |
| **covered**   | The topmost `GuiObject` at its centre (`GetGuiObjectsAtPosition`) is neither it nor inside it. |
