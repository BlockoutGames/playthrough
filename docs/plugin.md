# Studio plugin

The **Playthrough** panel is a test explorer for the Studio you have open. It runs your spec files
against the game as it is open there, synced from disk by Rojo or Argon. There is no place to
build and no second Studio to start, so a run starts in seconds. `playthrough serve` reads the
specs from disk, prints each result in its terminal as `playthrough run` does, and writes the
[HTML report](report.md) of each run.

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
