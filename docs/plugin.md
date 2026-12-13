# Studio plugin

The **Playthrough** panel runs your spec files in the Studio you have open, against the game as
it is open there (synced from disk by Rojo or Argon). There is no place to build and no second
Studio to start, so a run starts in seconds. `playthrough serve` reads the specs from disk and
prints each result in its terminal, as `playthrough run` does.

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

## Running specs

1. Open your game in Studio and sync it with Rojo or Argon as usual.
2. In the project's folder, start the server:

   ```bash
   playthrough serve
   ```

3. In the panel, press **Connect** (the address is `localhost:34873`; `--port` changes it). The
   panel lists the spec files.
4. Press **Run** beside a spec file, or **Run all**. Each test shows as passed (✓), failed (✗,
   with its message) or skipped (-). The terminal running `playthrough serve` prints the same
   results, with the full failure reports.

Each run reads the spec files from disk again, so edit a spec and press **Run** again.

## What a run does

For each spec file the plugin puts what `playthrough run` puts in its test place into the open
place: `ReplicatedStorage.Playthrough` (the specs and the runtime), `PlaythroughServer` in
`ServerScriptService` and `PlaythroughClient` in `StarterPlayerScripts`. It then starts a
multiplayer test with the spec's number of players (a Run session for `clients = 0`), with the
spec's `network` and `dataStores`, and takes those instances out again when the test ends.

Each of them carries the attribute `PlaythroughHarness`; any left over by a run Studio stopped
is removed before the next one. The game's own instances are never changed, but Studio counts
the insert as a change to the place.

## Limits

- Stop any test you started yourself before a run: a run starts its own.
- `--coverage`, `--trace` and `--grep` are for `playthrough run` for now.
- The panel shows results as text. Jumping to a failure's line, coverage in the editor and a
  locator picker are on the [roadmap](roadmap.md).
- `playthrough serve` listens on localhost only. It sends the spec and runtime sources to
  whoever asks, so do not forward its port.
