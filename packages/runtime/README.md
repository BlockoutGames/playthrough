# <img src="https://raw.githubusercontent.com/BlockoutGames/playthrough/main/docs/assets/icon-128.png" width="32" align="top" alt=""> packages/runtime

The runtime: the Wally package `blockoutgames/playthrough` (this folder is what `wally publish`
sends), and the code that runs inside Roblox during a test session. Specs require it; the CLI
mounts it into the test place, and loads its shared half in Lune for unit specs.

```text
src/
  init.luau     The public API: spec, test, describe, expect, clientFunction, the harness entry points
  Shared/       Pure: runs in Roblox and in Lune
  Roblox/       Engine code both harnesses use
  Server/       The server harness: runs a spec file in a Studio session
  Client/       The client harness: carries out the server's commands on a player's screen
```

| Module                 | Owns                                                                        |
| ---------------------- | --------------------------------------------------------------------------- |
| `Shared/Spec.luau`     | Declaring specs: tests, `describe` blocks, hooks, client functions          |
| `Shared/Runner.luau`   | Running collected tests: only/skip/grep, hooks per block, timeouts, results |
| `Shared/Conditions.luau` | Network conditions: presets and checks for the `network` option          |
| `Shared/Expect.luau`   | Matchers; locator matchers are forwarded to the client                      |
| `Shared/Mock.luau`     | `jest.fn` and `jest.spyOn`: functions that record their calls               |
| `Shared/Jest.luau`     | Jest-Lua's globals on the runner, for specs written for Jest-Lua            |
| `Shared/Locator.luau`  | Locators: recipes for elements, sent to a client to resolve                 |
| `Shared/Protocol.luau` | The names, messages and result shapes the pieces agree on                   |
| `Shared/Trace.luau`    | Traces: commands written as the test wrote them, screens kept short         |
| `Shared/Values.luau`   | Formatting, deep comparison and text matching                               |
| `Roblox/Network.luau`  | Recording remote events, and finding a remote a test names                  |
| `Server/Harness.luau`  | Entry: loads the spec, waits for players, runs it, ends the test            |
| `Server/Session.luau`  | What a test receives: clients, `addClients`, `waitFor`, `step`, remote events, the channel |
| `Server/ClientHandle.luau` | One player as a test sees it: locators, keyboard, mouse, the world, `call`, remotes, `leave` |
| `Server/Logs.luau`     | The game's errors and warnings during a run                                 |
| `Server/DataStores.luau` | The in-memory DataStoreService a session's game saves to, seeded by `dataStores` |
| `Client/Harness.luau`  | Entry: readies the screen, answers commands                                 |
| `Client/Commands.luau` | The command table                                                           |
| `Client/Actions.luau`  | Actions and the waiting before them (visible, settled, enabled, on top)     |
| `Client/Matchers.luau` | Locator assertions, retried every frame                                     |
| `Client/Reads.luau`    | Reads that do not wait: count, text, attributes, bounding box               |
| `Client/Query.luau`    | Resolving locators, visibility, enabled, covered, scrolling                 |
| `Client/Input.luau`    | Real input through `VirtualInput`                                           |
| `Client/Surfaces.luau` | Where a `SurfaceGui` or `BillboardGui` element shows on the screen          |
| `Client/World.luau`    | Walking, `ProximityPrompt`s and clicking parts in the 3D world              |
| `Client/Screen.luau`   | The top bar's inset and Roblox's chat                                       |
| `Client/Snapshot.luau` | The screen as text for failure reports                                      |

Rules: `Shared/` never touches `game` or `task` directly (a host injects what it needs), so Lune
loads it and `tests/runtime/` covers it. Modules require each other with string requires
(`./Sibling`, `../Shared/Name`, `@self/Child` in `init.luau`), which resolve the same in Roblox
and in Lune. Everything a spec can call is documented in `docs/api.md`. A change to
`Shared/Protocol.luau` is a change to the contract between the CLI and the runtime.
