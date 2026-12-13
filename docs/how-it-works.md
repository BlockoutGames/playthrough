# How it works

What happens between `playthrough run` and the report, and why each part is the way it is.

## The pieces

| Piece      | Where             | Ships as                                    | Runs in                         |
| ---------- | ----------------- | ------------------------------------------- | ------------------------------- |
| Runtime    | `packages/runtime/` | Inside the CLI, which `init` copies into the project | Roblox: the server and each client |
| CLI        | `packages/cli/`     | The `playthrough` executable (Rokit)        | Lune, on the developer's machine |

The CLI carries a copy of the runtime's sources, so a project needs nothing else. A runtime of
the project's own at that path, one `init` did not write, wins when both are there.

The runtime's `Shared/` half is pure and runs in both places. `Spec` collects a file's tests and
`describe` blocks; `Runner` decides which run (only, skip, grep), runs each block's hooks around
its tests and enforces timeouts. The Studio server harness and `playthrough test` (unit specs in
Lune) both use them, with the host's threads and clock passed in, so a spec behaves the same in
either. `Protocol` names everything the CLI and the runtime agree on: instance names, messages
and the result's shape.

## 1. Building the test place

`studio/place.luau` builds the game with the project's own Rojo project into `.playthrough/work/game.rbxl`,
then builds a second, tiny Rojo project that mounts the spec folder and the runtime at their
project paths, and puts the result in `ReplicatedStorage.Playthrough.Root`. Because the
relative paths are the same, `require("../../DevPackages/Playthrough")` in a spec resolves in
Roblox exactly as it does on disk. The runtime mounted is the project's own copy when it
has one, otherwise the copy built into the CLI (also in place of the copy `playthrough init`
wrote for the editor).

It adds two short scripts: `PlaythroughServer` in `ServerScriptService` and
`PlaythroughClient` in `StarterPlayerScripts`. Each requires the runtime and calls `runServer`
or `runClient`. A module, `ReplicatedStorage.Playthrough.DataStores`, hands the game the
session's in-memory DataStores ([Saves](reference/api/remotes.md#saves)). The result is `.playthrough/work/test.rbxl`, and each worker gets its own copy,
because Studio locks a place file it has open.

## 2. Starting Studio

Each worker writes a boot script and starts Studio once:

```text
RobloxStudioBeta --task RunScript --localPlaceFile worker-1.rbxl --runScriptFile loop.luau --quitAfterExecution
```

On Windows the command goes through a short PowerShell helper (Lune cannot call Win32 itself)
unless the run is `--headed`: it puts itself in a job object that ends its processes when it
ends, creates a desktop named `Playthrough` in the user's window station, and starts Studio there
with `STARTUPINFO.lpDesktop`. Windows draw only on the desktop being shown, and input reaches
only that one, so nothing on the hidden desktop is seen or takes focus; the player windows
Studio opens inherit its desktop. Rendering and layout still run: the engine lays out every GUI
and the tests read that layout, never pixels. The helper exits with Studio's exit code. If it
cannot make the desktop or start Studio, the run starts Studio visibly and says so.

The boot script runs in Studio's edit session with plugin permissions. It asks the CLI over
localhost HTTP for a spec file (`studio/host.luau`), requires the spec module to read `clients`,
then calls `StudioTestService:ExecuteMultiplayerTestAsync(clients, args)`: the same multiplayer
test as the **Test** tab, with a server and that many player windows. `args` tells the server
harness which spec to run. The call returns when the server ends the test with
`StudioTestService:EndTest(result)`; the script posts the result back and asks for the next file.

Every file gets a fresh test session: a new server and new players, nothing carried over. Only
the edit Studio is shared, which saves its launch and quit per file. HTTP is on only while the
script talks to the CLI, so each session starts with the game's own `HttpEnabled`. A Studio that
crashes or passes a file's timeout is stopped and the next file opens a new one; with
`[studio] reuse = false`, or when a Studio cannot reach the CLI, each file gets its own launch
with a boot script that runs that file and quits.

## 3. The session

The **server harness** (`Server/Harness.luau`) reads the test arguments (and does nothing in a
session Playthrough did not start), creates the `Channel` remote, requires the spec, waits for
every client to say it is ready, and runs the tests through `Runner`. Each test receives the
`Session` (`Server/Session.luau`).

The **client harness** (`Client/Harness.luau`) waits for the game to load and for Roblox's top bar to
take its space (until then, positions are off by the inset), hides Roblox's chat unless the spec
asks for it, forwards the client's errors and warnings to the server, and answers commands.

Once the players are in, both harnesses record remote events (`Roblox/Network.luau`): the server
what clients send, each client what the server sends it, stamped with the server's clock, which
every side shares. Recording starts late on purpose: Roblox hands events fired before anything
listens to the first listener, and that must be the game's own script.

A test runs on the server. When it calls `player:getByText("Buy"):click()`, the server sends a
command over the channel; the client finds the element, waits until it can be acted on, acts,
and replies. A failure carries the client's screen as text (`Client/Query/Snapshot.luau`).

### The integration session

The integration level ([Test levels](guide/levels.md)) builds the same place, with the integration
specs mounted where they are on disk, or left where the game's own Rojo project puts them. Jest-Lua
`JestGlobals` modules are pointed at the runtime's Jest globals, and a module that returns
nothing (a Jest-Lua spec) gets `return nil`, since a Roblox module must return one value.

Its boot script calls `StudioTestService:ExecuteRunModeAsync(args)`: a **Run** session, the
server alone, with the list of files to run. The harness hands the session to
`Server/Integration.luau`, which runs the files one after another, each in its own timeout,
reseeding the in-memory DataStores before each file and each retry, and prints each file's
result as it ends, as the result chunks below. A session that dies keeps every result it
printed; the CLI starts a new one for the files it never reached. `studio/workers.luau` gives
each worker its own copy of the place and feeds it jobs (an end-to-end file, or an integration
session) from one queue.

Each phase of a Studio run is printed as a `PLAYTHROUGH_TIMING` mark and read back from the log,
so the JSON results carry where the time went ([Timings](reference/cli.md#timings)).

## 4. Finding and waiting

`Client/Query/Query.luau` resolves a locator's steps from `PlayerGui` down, every time. An action then waits,
frame by frame, until its single element is visible, enabled, in the same place for two frames
and the topmost element at its centre, scrolling `ScrollingFrame`s if they hide it.

## 5. Input

`Client/Input/Input.luau` drives `UserInputService:CreateVirtualInput()`. Roblox processes that input as it
does hardware input, so `Activated`, `MouseButton1Click`, `FocusLost` and `InputBegan` fire as
they would for a player. Positions from `AbsolutePosition` are below the top bar, and
`VirtualInput` takes window positions, so the top-bar inset is added. Roblox refuses virtual
input over its own interface (the top bar, chat, menus); Playthrough turns that refusal into a
readable error.

## 6. The result

The boot script prints the result as JSON. Studio writes the edit session's output to its own
log file (it accepts `--outputFile` but does not write it), and cuts lines at 1022 characters, so
the result is printed in numbered chunks of 800 characters. The CLI finds the session's log by
the boot file's path in its command line, puts the chunks back together, and drops a result with
a missing chunk rather than misread it.

## Limits

- **Studio only.** `VirtualInput` and `StudioTestService` exist only in Studio, so tests do not
  run in a live server.
- **Windows and macOS.** Studio does not run on Linux.
- **Windows on screen on macOS.** Background mode is Windows only: on macOS (and with
  `--headed`) Studio opens visible windows for the server and each player, and real input on
  them interferes with the test.
- **The player's own interface.** Locators search `PlayerGui`, world `SurfaceGui`s and
  `BillboardGui`s included when they sit there with an `Adornee`. Roblox's own interface (the top
  bar, chat, menus) can be neither found nor clicked.
- **Mouse and keyboard only.** `VirtualInput` has no touch or gamepad events, so a spec plays as
  a desktop player.
