# Unit specs with a world

`Playthrough.world()` runs your game's own modules in Lune, against a small Roblox engine. A world
is one side of the game: a server, or a client with its `LocalPlayer`. It has its own `game`
built from your Rojo sourcemap, its own module cache, its own clock. Unit specs only: at the
integration and end-to-end levels the engine is real, and `world()` errors there.

```luau
local world = Playthrough.world()                       -- a server
local Shop = world:require("src/server/Services/Shop.luau")
local player = world:join(7)
Shop.buy(player, "sword")
expect(player:GetAttribute("Coins")).toBe(90)
```

## What it gives

- **Real instances.** Every `Instance` is one of Lune's (`@lune/roblox`), so class names,
  properties, defaults, attributes, tags, `Clone` and `FindFirstChild` are Roblox's own. Code
  holds a stand-in that forwards to it; `typeof` says `"Instance"`.
- **Every event, by Roblox's reflection.** `Changed`, `GetPropertyChangedSignal`,
  `ChildAdded`/`ChildRemoved`, `DescendantAdded`/`DescendantRemoving`, `AncestryChanged`,
  `Destroying`, `AttributeChanged` and `GetAttributeChangedSignal` fire when code writes through
  them. They run at once or deferred, as your place's `Workspace.SignalBehavior` says (deferred
  when it says nothing, as on Roblox); `world({ signals = "immediate" })` overrides it.
- **Roblox's rules where Lune is looser or stricter.** `Destroy` leaves an instance readable with
  its `Parent` locked and its connections gone; read-only properties refuse writes; a callback
  (`OnServerInvoke`) cannot be read back; `Text = 5` becomes `"5"`; `Material = "Neon"` becomes
  the Enum item; a part's `Position` moves its `CFrame`; a reference (`Adornee`) goes back to
  `nil`; each EnumItem is one value, so a table keyed by one finds it, and belongs to its Enum
  (`item.EnumType == Enum.SortDirection`, `item:IsA("SortDirection")`). The world's code holds
  the world's own EnumItems, which reach Lune and your stubs as Lune's; `expect` counts one of
  each as the same item, but a spec calling the world's modules straight with an EnumItem passes
  `world.Enum`'s (`world.Enum.KeyCode.E`), which is the Enum the world's code sees. Lune's own
  datatypes' fields (`font.Weight`) give Lune's. `GetDescendants` is in
  tree order; a label's `ContentText` is its `Text` as a player reads it (rich text tags out); a
  ModuleScript the code made at run time runs its `Source` when required; a client's game `IsLoaded` (a server's says false, as Studio's does), and
  `workspace:GetServerTimeNow()` is the clock's Unix time. `RaycastParams.new()` has Roblox's
  defaults (unit specs have no physics: stub the `Raycast`). `settings()` (also `world.settings`) is
  Studio's GlobalSettings, with its `Network` settings, and in a `plugin = true` world its
  `Studio` settings: stub `StudioTheme`'s `GetColor` for `settings().Studio.Theme`, and
  `world:fire` its `ThemeChanged`.
- **Time that moves only when you say.** `world:advance(seconds)` runs 60 Hz frames:
  RunService's events (`PreRender` on the client, `Stepped`, `Heartbeat`...), then the
  `task.wait` and `task.delay` threads due, then deferred work. `os.clock`, `os.time`, `tick`,
  `time` and `DateTime.now` read the world's clock. A wait on the spec's own thread
  (`task.wait`, a signal's `Wait`, `WaitForChild`, `InvokeServer`) moves the clock until it is
  answered, so a spec can call code that waits. Fake timers (`Playthrough.timers`,
  `jest.useFakeTimers`) move the clock of each world the test made with their own: `advance(2)` is `world:advance(2)`.
- **A short list of services**, each in its own file under
  [`packages/cli/src/unit/world/builtins`](../../packages/cli/src/unit/world/builtins) with what it
  keeps and what it does not claim: Players (join, leave, spawn, `PlayerAdded`, `LocalPlayer`,
  `PlayerGui`, `Kick`), RunService, remotes and bindables, HttpService's JSON and GUIDs,
  CollectionService's tags, TweenService (goals set after the tween's time, `Completed`),
  DataStoreService (the in-memory stores integration specs get: versions, key info, listing),
  MessagingService, MemoryStoreService (hash maps, sorted maps, queues), MarketplaceService's
  receipts and `BindToClose`. The real ProfileStore runs on them.
- **Several servers and their clients.** Worlds made with one `Playthrough.cloud()` share its
  clock, DataStores, MessagingService and MemoryStoreService, as the servers of one game do. A
  client world made with `server = serverWorld` joins that server as a player; its remotes fire
  the remote at the same path in the other world at the next advance (a world does not
  replicate, so each makes its own).
- **What the code printed.** `print` and `warn` go to `world:output()`, not the console.

## What it refuses

Any engine method with no stand-in errors when called:

```text
Humanoid:MoveTo has no stand-in in unit specs: world:stub it, or test this at the integration level
```

A property the engine owns and Lune has no value for (`Humanoid.Health`, `AbsoluteSize`,
`Player.UserId`) errors until the spec gives it one with `world:set`; for instances the code makes
itself, set the class: `world:set("GuiBase2d", "AbsoluteSize", Vector2.new(380, 120))`. A world has no physics,
rendering, replication, pathfinding, sound or web services: stub what your module calls, or test
it at the integration level.

## The API

| Call | Does |
| ---- | ---- |
| `Playthrough.world(options?)` | A new world. `side`: `"server"` (default) or `"client"`; `userId`: the client's player; `signals`: `"immediate"` or `"deferred"`; `cloud`: a `Playthrough.cloud()` to share; `server`: the server world a client world joins; `plugin = true`: code gets Studio's `plugin` global (below). |
| `Playthrough.cloud()` | What several worlds share: one clock (advancing any world runs every world's frames), DataStores, MessagingService, MemoryStoreService. |
| `world.game`, `world.Instance` | The world's `game` and `Instance.new`. |
| `world.player` | The client's own player (client side only). |
| `world:require(path)` | A project file run in this world, with `script` and `game` from its tree; instrumented with `--coverage`. |
| `world:mock(path, value?)`, `world:spy(path)` | Every later require of that file, or of `"@lune/<name>"`, in this world gets `value`, or a copy of the real module whose functions are mocks returning nil (`spy`: calling the real ones). A ModuleScript of the world in place of `path` (with a `value`) stands in for a module the code makes at run time, which has no file. Returns what requires get ([Mocking](mocking.md)). |
| `world:stub(classOrInstance, method, fn?)` | Stands in for an engine method on one instance or every instance of a class. Returns a mock ([Mocks](../reference/api/expect.md#mocks)) whose calls start with the instance, and the built-in as `(instance, ...)` for an `fn` that acts and then lets the engine answer. Without `fn`, a spy on the built-in. |
| `world:fire(instance, event, ...)` | Fires an engine event: `Touched`, `Triggered`, `OnServerEvent`, `MoveToFinished`... |
| `world:callback(instance, name)` | The function code assigned to a callback: `OnServerInvoke`, `OnInvoke`, `ProcessReceipt`... |
| `world:set(instance, property, value)` | Sets a value the engine owns, firing its change events. Given a class name instead, every instance of the class reads the value while the engine gave it none. |
| `world.Enum` | The Enum the world's code sees: its EnumItems for a spec to pass straight to the world's modules. |
| `world.plugin` | In a world made with `plugin = true`, the Plugin your plugin's scripts see as `plugin`: `CreateToolbar` and its `CreateButton`, `CreateDockWidgetPluginGui` (and `Async`, with `DockWidgetPluginGuiInfo.new`) make instances inside it to find and `world:fire` (`Click`, `Unloading`); `GetSetting` and `SetSetting` keep values for the world; stub any other method (`OpenScript`). Plugin-only, so no integration contract checks it against Studio. |
| `world:join(userId?)`, `world:leave(player)`, `world:spawn(player)` | Players come and go; `spawn` gives a character and returns it. |
| `world:advance(seconds)` | Moves the clock on in 60 Hz frames. `advance(0)` runs what is deferred. |
| `world:close()` | Every player leaves, `BindToClose` runs and the clock moves until it returns (30 seconds at most), then the world's frames stop. A client world closing leaves its server. |
| `world:purchase(player, productId)` | `ProcessReceipt` runs with Roblox's receipt; returns its decision. Not granted, the receipt is offered again (same `PurchaseId`) when the player joins again. |
| `world:dataStores()` | The cloud's DataStoreService, with `fail(method, message?, times?)`, `budget(requestType, n)` and `requests` ([Saves](../reference/api/remotes.md#saves)). |
| `world:output()` | What the world's code printed and warned, and errors the engine logged: `{ { kind, text } }`. |
| `world:stats()` | `{ connections, threads, timers, instances, requires }`: what is still live, for leak checks. |

An error in code the world runs (an event handler, a delayed thread) fails the world call that
ran it, so it fails the test.

## Examples

A lamp a `ProximityPrompt` toggles, which turns itself off 10 seconds later
([`fixtures/world`](../../fixtures/world/src/server/Lamp.luau)):

```luau
prompt.Triggered:Connect(function(player: Player)
	part:SetAttribute("On", not part:GetAttribute("On"))
	part:SetAttribute("By", player.UserId)
end)
part:GetAttributeChangedSignal("On"):Connect(function()
	task.delay(10, function()
		part:SetAttribute("On", false)
	end)
end)
```

Only the engine fires `Triggered`, so the spec does, and moves the clock:

```luau
test("a prompt turns the lamp on for 10 seconds", function()
	local world = Playthrough.world()
	local lamp = world:require("src/server/Lamp.luau").build()
	local player = world:join(42)

	world:fire(lamp:FindFirstChildOfClass("ProximityPrompt"), "Triggered", player)
	expect(lamp:GetAttribute("On")).toBe(true)
	expect(lamp:GetAttribute("By")).toBe(42)

	world:advance(10)
	expect(lamp:GetAttribute("On")).toBe(false)
end)
```

A client controller, its sibling modules mocked, an engine method stubbed and a size the engine
would measure set by hand:

```luau
local world = Playthrough.world({ side = "client" })
local play, playFn = Playthrough.jest.fn()
world:mock("src/client/Controllers/SoundController.luau", { play = playFn })
world:stub("GuiService", "GetGuiInset", function()
	return Vector2.zero, Vector2.zero
end)
local Effects = world:require("src/client/Controllers/EffectsController.luau")

local layer = world.Instance.new("Frame")
world:set(layer, "AbsoluteSize", Vector2.new(800, 600))
layer.Parent = world.player.PlayerGui
```

## Held to the real engine

Each promise above is a contract spec in
[`fixtures/demo/tests/shared/contracts`](../../fixtures/demo/tests/shared/contracts), written
against `{ game, Instance, advance }`. Playthrough's own unit run holds a world to them
([`tests/contracts`](../../tests/contracts)); the demo's integration run holds Studio to the same
checks, with Roblox's `game`, `Instance` and `task.wait`.

The events, methods and callbacks each class has come from Roblox's API dump: `lune run api`
regenerates `packages/cli/src/unit/world/api.luau` from the Studio build of the day.
