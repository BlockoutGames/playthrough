# <img src="../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/runtime

The runtime: the Wally package `blockoutgames/playthrough` (this folder is what `wally publish`
sends), and the code that runs inside Roblox during a test session. Specs require it; the CLI
mounts it into the test place, and loads its shared half in Lune for unit specs.

```text
src/
  init.luau       The public API: spec, test, describe, expect, clientFunction, the harness entry points
  Shared/         Pure: runs in Roblox and in Lune
    Spec/         Declaring and running specs, and Jest-Lua's globals on top
    Assertions/   expect, snapshots, and the value helpers the matchers share
    Doubles/      Mock functions and fake timers
  Roblox/         Engine code both harnesses use
  Server/         The server harness: runs a spec file in a Studio session
  Client/         The client harness: carries out the server's commands on a player's screen
    Input/        Acting: real input, actions on elements, the 3D world
    Query/        Reading the screen: resolving locators, reads, matchers, the text snapshot
```

| Module                              | Owns                                                                        |
| ----------------------------------- | --------------------------------------------------------------------------- |
| `Shared/Spec/Spec.luau`             | Declaring specs: tests, `describe` blocks, hooks, client functions          |
| `Shared/Spec/Runner.luau`           | Running collected tests: only/skip/grep, hooks per block, timeouts, results |
| `Shared/Spec/Fixtures.luau`         | `test.extend` fixtures: set up before a test, torn down after it            |
| `Shared/Spec/Conditions.luau`       | Network conditions: presets and checks for the `network` option             |
| `Shared/Spec/Jest.luau`             | Jest-Lua's globals on the runner, for specs written for Jest-Lua            |
| `Shared/Assertions/Expect.luau`     | Matchers; locator matchers are forwarded to the client                      |
| `Shared/Assertions/Snapshots.luau`  | `toMatchSnapshot`: keys, comparing, and what the snapshot file should hold  |
| `Shared/Assertions/Values.luau`     | Formatting, deep comparison and text matching                               |
| `Shared/Doubles/Mock.luau`          | `jest.fn` and `jest.spyOn`: functions that record their calls               |
| `Shared/Doubles/Timers.luau`        | Fake timers: `task` and `os` on a clock the spec moves                      |
| `Shared/Locator.luau`               | Locators: recipes for elements, sent to a client to resolve                 |
| `Shared/Protocol.luau`              | The names, messages and result shapes the pieces agree on                   |
| `Shared/Trace.luau`                 | Traces: commands written as the test wrote them, screens kept short         |
| `Roblox/Network.luau`               | Recording remote events, and finding a remote a test names                  |
| `Server/Harness.luau`               | Entry: loads the spec, waits for players, runs it, ends the test            |
| `Server/Session.luau`               | What a test receives: clients, `addClients`, `waitFor`, `step`, remote events, the channel |
| `Server/ClientHandle.luau`          | One player as a test sees it: locators, keyboard, mouse, the world, `call`, remotes, `leave` |
| `Server/Logs.luau`                  | The game's errors and warnings during a run                                 |
| `Server/DataStores.luau`            | The in-memory DataStoreService a session's game saves to, seeded by `dataStores` |
| `Client/Harness.luau`               | Entry: readies the screen, answers commands                                 |
| `Client/Commands.luau`              | The command table                                                           |
| `Client/Screen.luau`                | The top bar's inset and Roblox's chat                                       |
| `Client/Input/Input.luau`           | Real input through `VirtualInput`                                           |
| `Client/Input/Actions.luau`         | Actions and the waiting before them (visible, settled, enabled, on top)     |
| `Client/Input/World.luau`           | Walking, `ProximityPrompt`s and clicking parts in the 3D world              |
| `Client/Query/Query.luau`           | Resolving locators, visibility, enabled, covered, scrolling                 |
| `Client/Query/Surfaces.luau`        | Where a `SurfaceGui` or `BillboardGui` element shows on the screen          |
| `Client/Query/Reads.luau`           | Reads that do not wait: count, text, attributes, bounding box               |
| `Client/Query/Matchers.luau`        | Locator assertions, retried every frame                                     |
| `Client/Query/Snapshot.luau`        | The screen as text for failure reports                                      |

Rules: `Shared/` never touches `game` or `task` directly (a host injects what it needs), so Lune
loads it and `tests/runtime/` (which mirrors these folders) covers it. Modules require each other with string requires
(`./Sibling`, `../../Shared/Locator`, `@self/Shared/Spec/Spec` in `init.luau`), which resolve the same in Roblox
and in Lune. Everything a spec can call is documented in `docs/api.md`. A change to
`Shared/Protocol.luau` is a change to the contract between the CLI and the runtime.
