# Writing tests

A guide to writing specs that are clear and stay reliable. The full list of functions is in the
[API reference](../reference/api/index.md).

## The shape of a spec file

```luau
--!strict
local Playthrough = require("../../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 2, actionTimeout = 5 }, function()
	test.beforeEach(function(session)
		-- runs before every test in this file
	end)

	test("a descriptive name of what a player does and sees", function(session)
		-- ...
	end)
end)
```

- `require` takes the runtime's path from the spec's folder, as Roblox's require-by-string
  does: `../../DevPackages/Playthrough` from `tests/e2e/`. `playthrough init` writes the runtime
  there, so it resolves on disk, in Studio and in your editor.
- One spec file is one Studio session. Its tests run in order, **in the same session**: the
  players, their screens and the server's state carry over from one test to the next. Write each
  test so it works from the state the previous one leaves, or reset in `beforeEach`.
- Starting Studio is the slow part (about 15 to 20 seconds). Many tests in one file are cheap;
  many files with one test each are not, unless you run them in parallel with `--workers`.
- `test.only` runs just that test in its file; `test.skip` leaves one out; `--grep` filters by
  name from the command line.
- The same test over several inputs is a loop, with the input in the name:

  ```luau
  for _, item in { "sword", "shield", "potion" } do
  	test(`buying a {item} takes its price`, function(session)
  		-- ...
  	end)
  end
  ```

## Players

`session:client(n)` returns player `n`, from 1 to the `clients` the spec asked for. Each has a
`player` field, the real `Player` on the server, and methods that act on that player's screen.

```luau
local alice, bob = session:client(1), session:client(2)
print(alice.player.Name) -- "Player1"
```

Players can join and leave in the middle of a test:

```luau
local carol = session:addClients(1)[1] -- waits until Carol has joined and her harness is ready
carol:leave()                           -- disconnects her and waits until the server sees it
```

### Server-only sessions

A spec with `clients = 0` runs the server alone, in a Studio **Run** session: the game's server
scripts and the engine, with no player windows to open. `session.clients` is empty and
`addClients` is refused.

For tests of services that need no player, such as a round timer, a DataStore wrapper or a
matchmaking queue, prefer the **integration level** ([Test levels](levels.md)): the same specs in
`tests/integration` share one server per worker instead of starting Studio for each file, so
five files take about 12 s instead of about 54 s. Keep `clients = 0` end-to-end specs for a file
that needs a server to itself.

```luau
return Playthrough.spec({ clients = 0 }, function()
	test("a round ends after its time", function(session)
		RoundService.start()
		session:waitFor(function()
			return RoundService.state() == "ended"
		end, { timeout = 10 })
	end)
end)
```

## Finding elements

Prefer what a player sees: text and role. A test written that way breaks only when the player's
experience changes, not when someone renames a Frame.

| Locator                                         | Finds                                                                     |
| ----------------------------------------------- | ------------------------------------------------------------------------- |
| `getByRole("button", { name = "Buy" })`         | A button whose text contains "Buy". Roles: `button`, `textbox`, `text`, `image`, `list`, `frame`, `video`, `viewport` |
| `getByText("Coins: 10")`                        | An element whose text contains it, case-insensitive                       |
| `getByText("Shop", { exact = true })`           | The whole text, case and all                                              |
| `getByText("^Coins: %d+$", { pattern = true })` | Text that matches a Luau pattern                                          |
| `getByTestId("buy-sword")`                      | `TestId` attribute. Use it when text repeats, changes or is translated    |
| `getByName("BuyButton")`                        | The instance's `Name`                                                     |
| `locator("TextButton.Primary")`                 | Roblox's [selector syntax](https://create.roblox.com/docs/reference/engine/classes/Instance#QueryDescendants) (`QueryDescendants`) |

Locators chain, each searching inside the one before:

```luau
local shop = player:getByTestId("shop")
shop:getByRole("button", { name = "Sword" }):nth(2):click()
shop:getByRole("button"):filter({ hasText = "Buy" }):first():click()
```

A locator is a recipe, not an element. It is resolved again every time it is used, so it never
goes stale when the interface is rebuilt.

**One element, or an error.** An action on a locator that matches several elements fails at once
and says how many it found. Narrow it with a parent locator, `exact`, a test id, `nth`, `first`
or `last`.

## Acting

```luau
button:click()
button:click({ button = "right" })     -- or rightClick()
button:dblclick()
item:hover()
nameBox:fill("Ada")                    -- clicks the box, clears it, types the text
nameBox:fill("Ada", { submit = true }) -- and presses Enter
nameBox:type(" Lovelace")              -- types after what is there
player:press("E")                      -- a key on the focused screen
player:press("Shift+E")                -- a chord
player:hold("W", 1.5)                  -- held for 1.5 seconds
list:wheel(-3)                         -- scrolls the list
row:scrollIntoView()
```

Before it acts, every action waits until its element is:

- **visible**: its own `Visible` and every ancestor's, its layer enabled, not faded out by a
  `CanvasGroup`, and on screen inside every clipping parent. If a `ScrollingFrame` hides it, the
  action scrolls it into view first;
- **enabled**: `Interactable` true up its ancestors, and not marked disabled;
- **still**: in the same place for two frames, so tweens and springs have settled;
- **not covered**: the topmost element at its centre is the element itself or inside it.

If it is not ready in time (five seconds by default), the action fails with the reason: "is
covered by Frame LoadingScreen", "has Visible = false", "is disabled".

## Checking

Locator assertions retry until they pass or time out, so they never need a wait before them:

```luau
expect(player:getByTestId("coins")).toHaveText("Coins: 2")
expect(player:getByText("Purchase failed")).toBeHidden()
expect(shop:getByRole("button")).toHaveCount(20)
expect(button).toBeDisabled()
expect(nameBox).toBeFocused()
expect(row).toHaveAttribute("Owned", true)
expect(label).toHaveProperty("TextColor3", Color3.new(1, 0, 0))
expect(button).never.toBeVisible()
expect(slowPanel).toBeVisible({ timeout = 15 })
```

Plain values are checked once, at once:

```luau
expect(player.player:GetAttribute("Coins")).toBe(2)
expect(inventory).toEqual({ "Sword", "Shield" })
expect(price).toBeGreaterThan(0)
```

When a server-side value changes a little later, poll it:

```luau
expect.poll(function()
	return alice.player:GetAttribute("Coins")
end, { timeout = 5 }).toBe(2)
```

## The server is right there

Tests run on the server, inside the game. They can read anything the server can, call your
services and set up state directly, which is much faster than clicking through menus:

```luau
local ServerScriptService = game:GetService("ServerScriptService")
local CurrencyService = require(ServerScriptService.Services.CurrencyService)

test("a player with enough coins can buy a sword", function(session)
	local player = session:client(1)
	CurrencyService.add(player.player, "coins", 100) -- arrange through the server
	player:getByRole("button", { name = "Buy Sword" }):click() -- act through the screen
	expect(player:getByText("Sword owned")).toBeVisible() -- assert what the player sees
	expect(CurrencyService.get(player.player, "coins")).toBe(0) -- and what the server holds
end)
```

Arrange through the server, act and assert through the screen: tests stay fast, and still prove
the path a player takes.

## The world

Players walk, use prompts and click things in the world, and so can a test:
`client:moveTo(part)`, `client:triggerPrompt(prompt)` and `client:clickPart(part)`. Each fails with
the reason a player could not do it (too far, off screen, behind a wall), so a failure points at
the level, not at the test. Buttons on a `SurfaceGui` or a `BillboardGui` are clicked with the
usual locators. See [The world](../reference/api/players.md#the-world).

## Running code on a client

For something only a client knows, declare a client function at the top level of the spec file,
then call it on a player:

```luau
local cameraMode = Playthrough.clientFunction("cameraMode", function(): string
	return workspace.CurrentCamera.CameraType.Name
end)

-- in a test:
expect(alice:call(cameraMode)).toBe("Custom")
```

Arguments and results cross the network, so they follow
[remote rules](https://create.roblox.com/docs/scripting/events/remote#argument-limitations): no
functions, no mixed tables.

## Steps and waiting

`session:step(name, fn)` names a part of a long test; the report lists each step and its time.
`session:waitFor(check, { timeout, message })` waits for a server-side condition that is not a
value to compare:

```luau
session:step("round starts", function()
	session:waitFor(function()
		return workspace:GetAttribute("RoundActive") == true
	end, { timeout = 30, message = "the round to start" })
end)
```

## Keeping tests reliable

- **Never `task.wait(seconds)` for the interface.** Wait for what you expect instead: an
  assertion, `waitFor`, `expect.poll`.
- **Do not touch the test windows during a run.** The test moves the real Studio pointer.
- **Give tests what they need.** A test that needs 100 coins gives the player 100 coins; it
  does not hope an earlier test left them.
- **Hidden chat.** Roblox's chat window and bar are hidden during tests, because they cover the
  top-left corner of the screen. A spec about chat sets `showChat = true`.
- **Errors count, if you ask.** `failOnErrors = true` fails a test when the game logs an error
  while it runs. Roblox's own scripts (`[Roblox]…`) are ignored.
