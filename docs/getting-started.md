# Getting started

This guide takes a Rojo project from nothing to a passing end-to-end test. It takes about ten
minutes, most of it Studio starting.

## What you need

- **Roblox Studio**, installed and signed in, on Windows or macOS. Playthrough starts it for you.
- **[Rokit](https://github.com/rojo-rbx/rokit)**, which installs command-line tools per project.
- A **[Rojo](https://rojo.space)** or **[Argon](https://argon.wiki)** project: a folder with a
  `default.project.json` that builds your game (for Argon, set `builder = "argon"`). If you use Wally, add the package below; if not, Playthrough brings its own copy of
  the runtime.

## 1. Install

```bash
rokit add rojo-rbx/rojo              # if the project does not have Rojo yet
rokit add BlockoutGames/playthrough  # the playthrough command
```

With Wally, add the runtime as a dev dependency, so your specs get types and autocompletion:

```toml
# wally.toml
[dev-dependencies]
Playthrough = "blockoutgames/playthrough@0.1.0"
```

```bash
wally install
```

Dev dependencies install to `DevPackages/`, which is where specs find Playthrough by default.

## 2. Set up the project

```bash
playthrough init
```

This writes `playthrough.toml` with the defaults written out, an example spec at
`e2e/Example.e2e.luau`, and `.playthrough/` in `.gitignore` (the report, and the folder Playthrough builds in).
Then check that everything a run needs is there:

```bash
playthrough doctor
```

```text
  ok    config (playthrough.toml)
  ok    Roblox Studio at C:/Users/you/AppData/Local/Roblox/Versions/version-…/RobloxStudioBeta.exe
  ok    rojo Rojo 7.7.1
  ok    project default.project.json
  ok    1 spec file(s) in e2e
  ok    runtime from the project (DevPackages/Playthrough)

ready to run
```

## 3. Give your interface something to find

Tests find elements the way a player does, by text and role, so a button labelled **Shop** is
found with `getByRole("button", { name = "Shop" })` and nothing else. When text changes often or
repeats, give the element a `TestId` attribute in the code that builds it:

```luau
shopButton:SetAttribute("TestId", "open-shop")
```

## 4. Write a test

Replace `e2e/Example.e2e.luau` with a test of your own game. This one opens a shop:

```luau
--!strict
local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect

return Playthrough.spec({ clients = 1 }, function()
	test("the shop opens and closes", function(session)
		local player = session:client(1)
		local shop = player:getByTestId("shop")

		expect(shop).toBeHidden()
		player:getByRole("button", { name = "Shop" }):click()
		expect(shop).toBeVisible()

		shop:getByRole("button", { name = "Close" }):click()
		expect(shop).toBeHidden()
	end)
end)
```

A few things to notice:

- The file name ends in `.e2e.luau`. That is how the runner finds it.
- The spec returns `Playthrough.spec(options, body)`. `clients = 1` asks for one player.
- `session:client(1)` is that player. Everything you call on it happens on their screen.
- There are no waits. `click` waits for the button to be clickable, and `expect(...).toBeVisible()`
  keeps checking until it is true, up to five seconds by default.

## 5. Run it

```bash
playthrough run
```

Studio opens, starts a test session with one player, runs the test and closes. On Windows all of
it happens out of sight, on a desktop of its own; add `--headed` to watch. On macOS the windows
show: **leave them alone while it runs**, as your mouse on a test window is the same pointer the
test moves.

```text
Building the test place from default.project.json...
Running 1 spec file with 1 Studio instance (runtime: project)

  ✓ e2e/Example.e2e.luau › the shop opens and closes (0.3s)

  1 passed (21.4s)
```

Most of that time is Studio starting. A spec file with ten tests takes barely longer than one
with a single test, so group related tests in one file.

## When a test fails

Break the test on purpose, say by expecting the wrong text, and run it again:

```text
  1) e2e/Example.e2e.luau:12 › the shop opens and closes
     client 1: expect(getByTestId("shop")).toHaveText("Shop!"): got "Shop" after 5s
     Screen:
       - ScreenGui ShopGui
         - TextButton "Shop" #ShopButton [TestId=open-shop]
         - Frame #Shop [TestId=shop]
           - TextLabel "Shop" #Title
```

You get the line in your spec, what was expected and what was there, and the player's screen as
text at that moment: every visible element with its text, name and test id.

## Faster levels

Not every test needs a player. A module's logic can be a **unit** spec in `tests/unit`, run in
Lune in milliseconds; a service that needs the real engine but no player (a DataStore wrapper,
what the server builds) can be an **integration** spec in `tests/integration`, where every file
shares one Studio server. The same API works at every level, and one command runs them all:

```bash
playthrough test           # unit, then integration, then end-to-end
```

[Test levels](levels.md) says which to pick and how to lay the folders out.

## Next

- [Writing tests](writing-tests.md): more players, server state, keyboard, patterns that stay
  reliable.
- [API reference](api.md): everything a spec can call.
- [Continuous integration](ci.md): run the suite on every push.
