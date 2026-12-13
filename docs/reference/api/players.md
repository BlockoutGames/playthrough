# Sessions and players

The session a test gets, its players, walking and prompts in the world, and network conditions.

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
| `session:dataStore(name, scope?)`           | A store of the session's in-memory DataStores, the one the game saves to ([Saves](remotes.md#saves)). |

## Client

One player. Methods that touch the screen send a command to that player's client and wait for
the answer.

| Member                                            | Does                                                            |
| ------------------------------------------------- | --------------------------------------------------------------- |
| `client.player`                                   | The `Player`, on the server.                                    |
| `client.index`                                    | Its number in the session.                                      |
| `client:getByText(text, { exact?, pattern? })`    | A [locator](locators.md#locator) over the whole screen.                    |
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
