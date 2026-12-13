# Configuration

## `playthrough.toml`

In the project folder. Every key is optional, and a project that keeps every default needs no
file at all. An unknown key is an error, so a typo never goes unnoticed.

```toml
project = "default.project.json"    # the Rojo project the test place is built from
builder = "rojo"                    # what builds it: "rojo" or "argon"
specs = "e2e"                       # the folder searched for *.e2e.luau files
unit = "tests"                      # the folder searched for unit specs (*.spec.luau, *.test.luau)
runtime = "DevPackages/Playthrough" # where specs require Playthrough from
timeout = 300                       # seconds per spec file, Studio's start included
workers = 1                         # Studio instances run side by side
retries = 0                         # times a failed spec file runs again (0 to 5)
coverage = ["src"]                  # what --coverage measures
coverageThreshold = 0               # --coverage fails the run below this percentage
# coverageDir = "coverage"          # the coverage report elsewhere than .playthrough/coverage
report = ".playthrough"             # where the HTML report is written
# studio = "C:/path/to/RobloxStudioBeta.exe"   # only to pin a Studio build
```

### `builder`

What builds the place from `project`: `"rojo"` ([Rojo](https://rojo.space)) or `"argon"`
([Argon](https://argon.wiki)). Both read the same project files, and Playthrough uses each the same
way: `build` for the place, `sourcemap` for `--coverage`. Install Argon with Rokit
(`rokit add argon-rbx/argon`): an Argon installed on its own checks for updates when it starts,
and installs them when no one is there to answer.

### `specs`

Spec files are `*.e2e.luau` anywhere under this folder. In the test place, the folder is mounted
under `ReplicatedStorage.Playthrough.Root` at the same relative path, so a spec's string requires
work the same in Roblox as on disk.

### `unit`

Unit spec files are `*.spec.luau` anywhere under this folder, run by `playthrough test`, and
Jest-Lua's `*.spec.lua`, `*.test.luau` and `*.test.lua`. A Jest-Lua project with specs in
`__tests__` folders beside the code sets `unit = "src"`.

### `runtime`

The path specs require Playthrough from, relative to the project. When the folder exists (a Wally
install), it is mounted beside the specs. When it does not, the copy of the runtime built into the
`playthrough` executable is mounted there instead, so a project without Wally works too. Keep the
spec folder and the runtime apart: neither may sit inside the other.

### `coverage`, `coverageThreshold`, `coverageDir`

What `--coverage` measures, the total below which it fails the run, and where it writes its
report: by default `coverage/` inside the report folder, where the HTML report's Coverage tab
opens it. See [Coverage](coverage.md).

### `report`

The folder for the [HTML report](report.md), its history and the coverage report (default
`.playthrough`, which also holds Playthrough's working files in `work/`). Keep it between runs for
the trend to grow. `--report <folder>` overrides it for one run.

## Spec options

Each spec file sets its own options in `Playthrough.spec(options, body)`: `clients`, `timeout`,
`actionTimeout`, `failOnErrors` and `showChat`. They are listed in the
[API reference](api.md#spec-options).

## What the runner adds to the test place

Only in `.playthrough/work/test.rbxl`, never in your project:

| Instance                                      | Is                                                    |
| --------------------------------------------- | ----------------------------------------------------- |
| `ReplicatedStorage.Playthrough.Root`          | The spec folder and the runtime, at their project paths. |
| `ReplicatedStorage.Playthrough.Channel`       | The `RemoteEvent` the server and clients talk through. |
| `ServerScriptService.PlaythroughServer`       | Starts the server harness.                            |
| `StarterPlayer.StarterPlayerScripts.PlaythroughClient` | Starts the client harness.                   |

The harness does nothing unless Studio started the session for Playthrough, so a test place
opened by hand plays normally.
