---
name: playthrough
description: Write, run and fix Playthrough tests for a Roblox game - end-to-end specs (*.e2e.luau) that drive real players in Roblox Studio, unit specs (*.spec.luau) in Lune, and coverage gaps. Use when adding or changing a feature that needs a test, when a Playthrough run fails, or when asked to raise coverage.
---

# Playthrough

Playthrough tests a Roblox game the way a player plays it. An **end-to-end spec**
(`tests/e2e/`, or `*.e2e.luau` anywhere) runs on the server of a real Studio play session with
real players; it clicks, types and reads their screens, and can call the game's server code
directly. An **integration spec** (`tests/integration/`) runs on a real server with no players.
A **unit spec** (`tests/unit/`) runs in Lune, without Studio, for code that never touches `game`.
Each level's folder is its `specs` in `playthrough.toml`.

Specs require the runtime by relative path from their folder:
`require("../../DevPackages/Playthrough")` from `tests/e2e/`. If that folder is missing, run
`playthrough init`: it writes the runtime there (and never overwrites the project's files).

## Commands

```bash
playthrough test                     # unit specs, seconds; run these first
playthrough inspect src/shared/Shop.luau --json  # functions, types, which are tested
playthrough generate src/shared/Shop.luau        # write tests for the untested ones
playthrough run                      # every e2e spec, one Studio session per file
playthrough run shop --grep "buys"   # files whose path contains "shop", tests whose name contains "buys"
playthrough run --json results.json  # every result, with each failure's screen, as JSON
playthrough test --coverage          # also: coverage table, the report's Coverage tab, .playthrough/coverage/lcov.info
playthrough doctor                   # what is missing (Studio, Rojo, project, runtime)
playthrough survey --write           # play the game once, list what it has, write specs for it
```

With the `playthrough` MCP server connected (`playthrough mcp`), prefer its tools: they answer
in a few lines instead of a whole run's output. `last_results` or `list_tests` first;
`run_tests` with `level`, `files` or `grep` to run as little as needed; `get_failure` for one
failure (error, source lines, screen, game errors); `read_log` to grep a log; `coverage_gaps`
after a run with `coverage = true`; `flaky_tests` before blaming a test. For a game with no
specs: `survey_game`, then `generate_survey_specs`, then `run_tests`. Before writing an e2e spec
by hand, `e2e_targets` gives the game's real locators, remotes and prompts as code. `session`,
client handles and locators are typed: in `--!strict`, a misspelled method is an error.

Exit code 0: passed. 1: a test failed or a file did not run. 2: the run could not start (read
the message; `playthrough doctor` says why). On Windows Studio runs out of sight (`--headed`
shows it); on macOS its windows open on screen. Either way, do not start two runs at once on one
machine: ending one Studio's test session ends every other's.

## Writing an end-to-end spec

```luau
--!strict
local Playthrough = require("../../DevPackages/Playthrough") -- from tests/e2e/
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("a player with enough coins buys a sword", function(session)
		local player = session:client(1)
		player.player:SetAttribute("Coins", 100) -- arrange on the server: fast
		player:getByRole("button", { name = "Buy Sword" }):click() -- act through the screen
		expect(player:getByText("Sword owned")).toBeVisible() -- assert what the player sees
		expect(player.player:GetAttribute("Coins")).toBe(0) -- and what the server holds
	end)
end)
```

- Find elements by what a player sees: `getByRole("button", { name = "Buy" })`, `getByText`.
  When text is ambiguous, set a `TestId` attribute on the element in the game and use
  `getByTestId("buy-sword")`. Narrow with `:filter`, `:nth(i)`, `:getByText` on a locator.
- Actions (`click`, `fill`, `hover`, `scrollIntoView`) wait until their one element is visible,
  enabled, settled and not covered. Locator assertions (`toBeVisible`, `toHaveText`,
  `toHaveCount`) retry until `actionTimeout`. Never add `task.wait(seconds)` to wait for the
  interface; wait for what you expect (`expect(...)`, `session:waitFor`, `expect.poll`).
- Each test sets up what it needs; tests in a file share one session, so never rely on an
  earlier test's state. Use `beforeEach` for shared setup.
- Several players: `Playthrough.spec({ clients = 2 }, ...)`, `session:client(2)`;
  `session:addClients(n)` for late joiners; `client:leave()`; `clients = 0` for a server-only
  integration spec.
- Saves: `dataStores = { PlayerData = { ["Player_-1"] = { coins = 500 } } }` in the spec's
  options seeds the session's in-memory DataStores (player n has UserId -n); the game swaps them
  in when `ReplicatedStorage.Playthrough` exists (`require(it.DataStores)`), and
  `session:dataStore(name):GetAsync(key)` reads what it saved.
- The world: `client:moveTo(part)`, `client:triggerPrompt(prompt)`, `client:clickPart(part)`;
  `SurfaceGui` and `BillboardGui` buttons take the usual locators (they must be in `PlayerGui`).
  To skip a walk, move the character on the server: `client.player.Character:PivotTo(cframe)`.
- Network: `session:waitForRemoteEvent("Buy")` returns what a client sent;
  `client:remoteEvents("Updated")` is what the server sent that player. Test the server's checks
  by playing a modified client: `client:fireServer("Buy", "sword", -1)`,
  `client:invokeServer("GetCoins")`. To check every RemoteEvent against an exploiter at once,
  `client:fuzzServer("Buy", { args = { "sword", 1 } })` fires it with hostile arguments (NaN,
  -1, huge strings, other players) and fails on a server error or a change to the player's
  leaderstats or attributes; `unchanged = function() ... end` names what else may not change.
- Leaks: `session:expectNoLeaks(function() open(); close() end)` runs the action over and over
  and fails when instances keep piling up on the server or a client, naming where.
- Properties: `Playthrough.check({ gen.array(gen.integer()) }, function(list) ... end)` runs a
  check on 100 generated inputs and shrinks a failure to the smallest input (any level).
- Something only a client knows: a top-level `Playthrough.clientFunction(name, fn)`, called
  with `client:call(fn, ...)`.

The full API: https://github.com/BlockoutGames/playthrough/blob/main/docs/reference/api/index.md

## Writing a unit spec

Start from the code, not a blank file. `playthrough inspect <module> --json` lists the module's
functions with their parameter and return types and the tests that already cover each;
`playthrough generate <module>` writes a test for each untested one into its spec (arguments
from the types, edge cases, checks that run) and adds to an existing spec without changing it.
Then replace each TODO with the exact value the behaviour should give, and run the spec. While
editing, `playthrough test --unit --watch` reruns what each save touches. Write
by hand only what generation cannot know: setup, collaborators, the expected values. To see
whether the specs would notice a bug, `playthrough mutate <module>` lists the small changes
(`<` for `<=`, `and` for `or`) no unit spec fails on: add a test for each survivor that matters.

Same `spec`, `test`, `describe`, hooks and `expect`, with no session. Require the module under
test by relative path (`require("../src/shared/Price")`), or by instance
(`require(script.Parent.Price)`, from the project's sourcemap). Roblox's datatypes
(`Vector3`, `CFrame`, `Color3`, `UDim2`, `Enum`) and `Instance.new` trees with attributes work;
signals, physics and services' methods do not. `Playthrough.timers.useFake()` makes code that
waits run at once. Stand in for collaborators with `Playthrough.jest.fn()`, or mock a whole
module with `Playthrough.mock("src/X.luau")` (or `"@lune/process"`) before requiring the code
under test, stub with `Playthrough.when(fn, args).returns(value)`, and check with
`toHaveBeenCalledWith`. A project that already has Jest-Lua specs keeps them: `playthrough test`
runs them unchanged; add new tests in the style the project already uses.

## Fixing a failure

Each failure gives the spec line, the message, the steps, the **screen as text** (every visible
element with its text, role and test id) and the game's errors during the test. Read the screen
before changing anything:

- The element is in the screen under another name or role: fix the locator.
- It is missing: the game never showed it. Check the server state and the game errors listed.
- "covered by": something sits on top (a popup, a loading screen). Close it or wait for it.
- Unsure what led there: run again with `--trace` and read `.playthrough/trace.html`, every
  command of the failed test with the screen after each.
- "did not run": the spec failed to load or Studio quit. Run again with `--keep` and read
  `.playthrough/work/` for the boot script and Studio's log.
- A test that fails only sometimes: `.playthrough/data/history.json` holds each test's
  status in the last 30 runs. Point the person at `playthrough show-report` (the Flaky page) to see it.

Fix the game when the game is wrong; fix the test only when the test is wrong. Do not loosen an
assertion or raise a timeout to make a failure go away.

## Generated specs

`playthrough survey --write` writes specs under `generated/` in each level's folder: smoke,
DataStores, remotes against bad arguments, join, interface and prompts. Each says at its top
what passing means. A failure there is usually a real finding (a remote handler that errors on
`nil`, a button under 4.5:1 contrast): fix the game, or edit the spec to match what the game
should do. Edited files are never overwritten; delete one to have it written again.

## Closing coverage gaps

`--coverage` lists each file's missed lines. Open the file at those lines, find the behaviour
they hold, and add a test of that behaviour (not of the lines). Lines a player reaches belong
in an e2e spec; pure logic in a unit spec.
