# Studio plugin

The **Playthrough** panel is a test explorer for the Studio you have open. It runs your spec files
against the game as it is open there, synced from disk by Rojo or Argon. There is no place to
build and no second Studio to start, so a run starts in seconds. `playthrough serve` reads the
specs from disk, prints each result in its terminal as `playthrough run` does, and writes the
[HTML report](report.md) of each run.

It also finds the best locator for an element ([Locator picker](#locator-picker)) and writes a
spec from what you do in a play session ([Recorder](#recorder)).

## Installing

Download `Playthrough.rbxm` from the [latest release](https://github.com/BlockoutGames/playthrough/releases/latest)
and put it in Studio's plugins folder:

| System  | Folder                                  |
| ------- | --------------------------------------- |
| Windows | `%LOCALAPPDATA%\Roblox\Plugins`         |
| macOS   | `~/Documents/Roblox/Plugins`            |

Or build it from a clone of this repository:
`rojo build packages/plugin/default.project.json --output <plugins folder>/Playthrough.rbxm`.

Studio picks the file up on its next start. The plugin adds a **Playthrough** button to the
Plugins tab, which shows the panel.

## Getting started

1. Open your game in Studio and sync it with Rojo or Argon as usual.
2. In the project's folder, start the server:

   ```bash
   playthrough serve
   ```

3. In the panel, press **Connect**. The address is `localhost:34873`, and `--port` changes it.

The panel lists every spec file and every test in it. To find the tests, it loads each spec in
the open place without starting a test session, which takes a moment.

## The test explorer

| Control           | Does                                                                          |
| ----------------- | ----------------------------------------------------------------------------- |
| **▶** beside a file | Runs that spec file.                                                        |
| **▶** beside a test | Runs that test alone. The rest of its file is skipped.                      |
| **Run all**       | Runs every spec file.                                                         |
| **Rerun failed**  | Runs only the tests that failed last time, and the files that did not run.    |
| **Watch**         | Runs specs again whenever you save, until you press it again.                 |
| **Trace**         | Keeps each failed test's commands and screens, to step through in the report.  |
| **Report**        | Opens the [HTML report](report.md) of the last run in your browser.           |

Each test shows as passed (✓), failed (✗), flaky (↻) or skipped (–), with its time. Under a
failure are its message and buttons that take you to the cause:

- **Open `e2e/Shop.e2e.luau:42`** opens the spec at the failing line in your code editor.
- **Open `ServerScriptService.Shop:31` in Studio** opens the game script that the error, or an
  error the game logged, points at. A client's copy of a script, under `Players`, leads to where
  it comes from, such as `StarterPlayerScripts`.

Clicking a test's name opens the spec at that test in your editor. `serve` starts VS Code's
`code` command. To use a different editor, set `PLAYTHROUGH_EDITOR` to its command, such as
`cursor` or `codium`, before starting `serve`.

Each run reads the spec files from disk again, so edit a spec and run it again.

### Watch

With **Watch** on, saving a spec file runs that spec again, and saving any other Luau file in the
game runs every spec. Rojo syncs the change into the place first. `serve` watches the spec folder
and the folders in `coverage` (`src` by default). A spec file added or removed updates the list.

## Coverage

The **Coverage** tab shows the coverage of the last run that measured it
(`playthrough run --coverage`, or `playthrough test --coverage`). Each script is listed with its
percentage, worst first. Click one to open it in Studio at its first missed line. A script the
sourcemap cannot place in the game opens in your editor instead. The plugin does not measure
coverage itself, because that would mean changing the game's scripts in the open place.

## Locator picker

The **Picker** tab finds the locators for an element. Select a GUI element in the Explorer,
under `StarterGui` (or under `PlayerGui` while the game runs), and the tab shows up to three
locators that match it and nothing else, best first, each with the reason it was chosen:

1. its `TestId` attribute: `getByTestId("buy")`;
2. its role and text, or its role when it is the only one of its kind:
   `getByRole("button", { name = "Buy" })`, with `exact = true` only when the plain form also
   matches "Buy all";
3. its text: `getByText("Coins: 10")`;
4. its `Name`, or a container's role filtered by a text inside it:
   `getByRole("frame"):filter({ hasText = "Sword" })`;
5. inside the nearest parent one of those finds alone:
   `getByRole("frame"):filter({ hasText = "Shield" }):getByRole("button", { name = "Buy" })`;
6. last, its place among the matches: `getByTestId("hotbar"):getByRole("button"):nth(2)`.

A locator counts as unique when it matches one element in the whole `StarterGui` (or
`PlayerGui`), searched as a spec's locators search. A `TextBox` is never named by its text, which
is what was typed into it.

Plugins cannot write to the clipboard, so each locator is in a read-only box: click it to select
it all, then press Ctrl+C. The code starts with `player:`, the `session:client(n)` it acts on.

While playing, the Recorder window (below) has a **Pick** button: press it, then click an element
in the game.

## Recorder

The recorder writes a spec from a play session.

1. Press **Play**. A **Playthrough Recorder** window opens in the game's client (the toolbar's
   **Recorder** button shows or hides it).
2. Press **Record**, then play as a player would. Each button clicked, text typed into a box,
   `ProximityPrompt` triggered and part clicked (a `ClickDetector`) becomes a line of the spec.
3. To check what the screen shows, press **Check text** and click the element: the spec gets
   `expect(locator).toHaveText(...)` with the text it shows now.
4. Press **Stop** in the window, or stop the game. The Recording tab shows the spec file; copy it
   from there, or stop the game and open the panel's **Recorder** tab.

```luau
local kioskPrompt = workspace:WaitForChild("Kiosk"):WaitForChild("Prompt") :: ProximityPrompt

return Playthrough.spec({ clients = 1 }, function()
	test("a recorded playthrough", function(session)
		local player = session:client(1)
		player:getByRole("button", { name = "Shop" }):click()
		player:getByRole("textbox"):fill("Ada", { submit = true })
		player:moveTo(Vector3.new(24, 3, -18.6))
		player:triggerPrompt(kioskPrompt)
		expect(player:getByTestId("coins")).toHaveText("Coins: 2")
	end)
end)
```

- A click goes through the picker's best locator for the button, found as it was pressed, before
  the game's own handler changes the screen. Typing becomes `fill` with the box's text when it
  loses focus, and `submit = true` when Enter ended it.
- A prompt or a part clicked walks the character to where the player stood (`moveTo`, written
  only when the player moved more than 4 studs since the last one), then uses `triggerPrompt` or
  `clickPart`.
- There are no waits: each action and assertion waits for its element itself.
- Keys pressed outside a text box, camera moves and walking with no prompt or part at the end
  are not recorded.

In the edit place, the **Recorder** tab shows the last recording (Studio keeps it in the
plugin's settings). **Save as spec** has `playthrough serve` write it into your project as a new
end-to-end spec, `Recorded.e2e.luau` in the e2e folder (`[run] specs`, `tests/e2e` by default),
then `Recorded2.e2e.luau` and so on: it never replaces a file, and never writes outside the
project. Its require of the runtime is set for where it lands, and it opens in your editor.
Without serve, **Save as script** saves it as a new `ModuleScript` in
`ServerStorage.PlaythroughRecordings` (`Recorded.e2e`, `Recorded2.e2e`, ..., never replacing
one), which you can undo; copy its source into a spec file to run it.

The recorder only starts in play sessions you start yourself: the sessions of a Playthrough run
carry the harness, and the plugin stays out of their windows.

## What a run does

For each spec file the plugin puts what `playthrough run` puts in its test place into the open
place:
- `ReplicatedStorage.Playthrough`, with the specs and the runtime
- `PlaythroughServer` in `ServerScriptService`
- `PlaythroughClient` in `StarterPlayerScripts`

It then starts a multiplayer test with the spec's number of players, using the spec's `network`
and `dataStores` options. A spec with `clients = 0` gets a Run session instead. When the test
ends, the plugin takes those instances out again. Listing the tests inserts and removes the same
instances, without starting a test.

Each of them carries the attribute `PlaythroughHarness`, so anything left over from a run Studio
stopped is removed before the next one. The game's own instances are never changed, but Studio
counts the insert as a change to the place.

## Limits

- Stop any test you started yourself before a run: a run starts its own.
- `serve` listens on localhost only. It sends the spec and runtime sources to whoever asks, so do
  not forward its port. It refuses any `POST` without the plugin's `X-Playthrough` header, so a
  web page open in your browser cannot start runs or open files.
