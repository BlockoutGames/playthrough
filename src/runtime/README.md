# src/runtime

The runtime: the Wally package `blockoutgames/playthrough`, and the code that runs inside Roblox
during a test session. Specs require it; the runner mounts it into the test place.

| Module          | Runs on          | Owns                                                                  |
| --------------- | ---------------- | --------------------------------------------------------------------- |
| `init.luau`     | everywhere       | The public API: `spec`, `test`, `expect`, `clientFunction`, the harness entry points |
| `Spec.luau`     | everywhere       | Declaring specs and collecting their tests and hooks (pure)           |
| `Expect.luau`   | everywhere       | Matchers; locator matchers are forwarded to the client (pure)         |
| `Values.luau`   | everywhere       | Formatting, deep comparison and text matching (pure)                  |
| `Server.luau`   | server           | The session: clients, commands, running tests, the result             |
| `Locator.luau`  | server           | Locators: recipes for elements, sent to a client to resolve           |
| `Client.luau`   | client           | The client harness: commands, waiting, actions, assertions            |
| `Query.luau`    | client           | Resolving locators, visibility, enabled, covered, scrolling           |
| `Input.luau`    | client           | Real input through `VirtualInput`                                     |
| `Snapshot.luau` | client           | The screen as text for failure reports                                |

Rules: the pure modules never touch `game`, so Lune tests them (`tests/runtime/`). Modules
require each other with string requires (`require("./Values")`), which work in Roblox and Lune.
Everything a spec can call is documented in `docs/api.md`.
