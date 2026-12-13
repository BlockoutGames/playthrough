# API reference

Everything a spec can use. For how to use it well, read [Writing tests](writing-tests.md).

```luau
local Playthrough = require("../DevPackages/Playthrough")
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe
```

## `Playthrough`

| Member                                   | Does                                                                  |
| ---------------------------------------- | --------------------------------------------------------------------- |
| `Playthrough.spec(options?, body)`       | Declares a spec file. `body` registers tests; it runs on the server.  |
| `Playthrough.test`                       | Registers tests and hooks (below).                                    |
| `Playthrough.describe`                   | Groups tests ([below](#describe)). The same function as `test.describe`. |
| `Playthrough.expect`                     | Assertions (below).                                                   |
| `Playthrough.clientFunction(name, fn)`   | Declares code a test can run on one client with `client:call`. Call it at the top level of the spec module; `name` is unique across the session. |
| `Playthrough.version`                    | The runtime's version, such as `"0.1.0"`.                             |

### Spec options

| Option          | Default | Meaning                                                                       |
| --------------- | ------- | ----------------------------------------------------------------------------- |
| `clients`       | `1`     | Players in the session at the start, 1 to 8.                                  |
| `timeout`       | `30`    | Seconds each test (and each hook) may take.                                   |
| `actionTimeout` | `5`     | Seconds an action waits for its element, and a locator assertion retries.     |
| `failOnErrors`  | `false` | Fail a test when the game logs an error while it runs (Roblox's own are ignored). |
| `showChat`      | `false` | Keep Roblox's chat window and bar on screen. Hidden by default: they cover the top-left corner. |

## `test`

| Call                                   | Does                                                         |
| -------------------------------------- | ------------------------------------------------------------ |
| `test(name, fn)`                       | A test. `fn(session)` runs on the server.                    |
| `test(name, { timeout = 60 }, fn)`     | A test with its own timeout in seconds.                      |
| `test.only(name, fn)`                  | Runs only the `only` tests of this file.                     |
| `test.skip(name, fn)`                  | Reported as skipped, not run.                                |
| `test.beforeAll(fn)` / `test.afterAll(fn)` | Once, before the first test of its block and after the last. |
| `test.beforeEach(fn)` / `test.afterEach(fn)` | Around every test in its block. `afterEach` runs even when the test failed. |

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

## Session

The value every test and hook receives.

| Member                                      | Does                                                                   |
| ------------------------------------------- | ---------------------------------------------------------------------- |
| `session:client(n)`                         | Player `n`, a [client](#client). Errors when there is no such player.  |
| `session:addClients(count)`                 | Adds players to the running session, waits until they are ready, returns their clients. |
| `session:waitFor(check, { timeout?, message? })` | Calls `check()` every frame until it returns a truthy value, and returns that value. |
| `session:step(name, fn)`                    | Runs `fn` as a named step, listed with its time when the test fails.   |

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
| `client:snapshot()`                               | The screen as text, as shown in failure reports.                |
| `client:call(clientFunction, ...)`                | Runs a client function on this player and returns its results.  |
| `client:leave()`                                  | Disconnects the player and waits until the server sees it.      |

Key names are `Enum.KeyCode` names (`"Return"`, `"LeftShift"`, `"F"`), single characters, or the
aliases `ctrl`, `control`, `shift`, `alt`, `enter`, `space` and `esc`. Roblox does not let tests
press keys bound to its own menus.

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
`toThrow(part?)`.

### Locators, retried until they pass

Each takes an optional last `{ timeout = seconds }` (default: the spec's `actionTimeout`).

`toBeVisible()`, `toBeHidden()`, `toBeEnabled()`, `toBeDisabled()`, `toBeFocused()`,
`toHaveText(text)` (the whole text, whitespace collapsed), `toContainText(text)`,
`toHaveCount(n)`, `toHaveAttribute(name, value)`, `toHaveProperty(name, value)`.

### Inverting and polling

`expect(x).never.toBe(y)` inverts any matcher. `expect.poll(read, { timeout?, interval? })`
calls `read()` until the matcher passes, for server-side values that change soon.

Matchers are called with a dot: `expect(x).toBe(1)`. A colon also works.

## Element states

| State         | Means                                                                              |
| ------------- | ---------------------------------------------------------------------------------- |
| **visible**   | `Visible` on it and every `GuiObject` ancestor, its `ScreenGui` enabled, not fully transparent through a `CanvasGroup`, at least partly on screen and inside every clipping ancestor. Elements in `SurfaceGui`s and `BillboardGui`s are not supported yet. |
| **enabled**   | `Interactable` on it and every ancestor, no `Disabled` attribute set to true, and a `TextBox` has `TextEditable`. |
| **covered**   | The topmost `GuiObject` at its centre (`GetGuiObjectsAtPosition`) is neither it nor inside it. |
