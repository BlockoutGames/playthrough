# Command line

```text
playthrough run [filters...] [options]   Run the spec files (*.e2e.luau)
playthrough init                         Add playthrough.toml and an example spec
playthrough doctor                       Check that everything a run needs is here
playthrough help                         Show the help
playthrough --version                    Print the version
```

Run every command from the folder that holds the project's `default.project.json` (or the
project named in `playthrough.toml`).

## `playthrough run`

Builds the test place, then runs each spec file in its own Roblox Studio session.

```bash
playthrough run                    # every spec file
playthrough run shop inventory     # files whose path contains "shop" or "inventory"
playthrough run --grep "buys"      # tests whose name contains "buys"
playthrough run --workers 4        # four Studio instances side by side
playthrough run --junit results.xml --json results.json
```

| Option             | Default                       | Meaning                                                     |
| ------------------ | ----------------------------- | ----------------------------------------------------------- |
| `--grep <text>`    |                               | Only tests whose name contains the text.                   |
| `--workers <n>`    | `workers` in the config, or 1 | Studio instances run side by side, 1 to 8.                  |
| `--timeout <s>`    | `timeout` in the config, or 300 | Seconds per spec file, Studio's start included.          |
| `--junit <file>`   |                               | Also write a JUnit XML report.                              |
| `--json <file>`    |                               | Also write every result as JSON.                            |
| `--studio <path>`  | the newest installed Studio   | Use this Studio executable.                                 |
| `--config <file>`  | `playthrough.toml`            | Read this config file.                                      |
| `--keep`           |                               | Keep each spec's boot script and Studio log in `.playthrough/`. |

Each worker needs its own Studio window and memory (about 1 to 2 GB per session with its
players). Two to four workers suit most machines.

### Exit codes

| Code | Means                                                                        |
| ---- | ---------------------------------------------------------------------------- |
| `0`  | Every test passed (or was skipped).                                          |
| `1`  | A test failed, or a spec file did not run (it failed to load, timed out, or Studio quit without a result). |
| `2`  | The run could not start: no Studio, no project, a Rojo build error, a bad option. |

### Output

```text
  ✓ e2e/Shop.e2e.luau › the shop opens and closes (0.3s)
  ✗ e2e/Shop.e2e.luau › buying a sword takes the coins (5.1s)

  1) e2e/Shop.e2e.luau:24 › buying a sword takes the coins
     client 1: expect(getByTestId("coins")).toHaveText("Coins: 0"): got "Coins: 100" after 5s
     Steps: open the shop (0.4s) › buy (0.2s)
     Screen:
       - ScreenGui ShopGui
         ...
     Game errors during the test:
       [server] ServerScriptService.Shop:41: attempt to index nil with 'price'
```

Colour follows `NO_COLOR` and `FORCE_COLOR`.

## `playthrough init`

Writes `playthrough.toml` (every default written out), `e2e/Example.e2e.luau`, and adds
`.playthrough/` to `.gitignore`. Files that exist are left alone.

## `playthrough doctor`

Checks the config, Roblox Studio, Rojo, the Rojo project, the spec folder and the runtime, and
says what is missing. Exits with `2` when something is.

## Environment

| Variable             | Meaning                                                  |
| -------------------- | -------------------------------------------------------- |
| `PLAYTHROUGH_STUDIO` | The Studio executable, when `--studio` and the config do not name one. |
| `NO_COLOR`           | No colour in the output.                                 |
| `FORCE_COLOR`        | Colour even when the output is not a terminal (CI logs). |
