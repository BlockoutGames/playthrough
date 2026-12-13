# Roadmap

Playthrough's aim is one free, open toolkit that covers every kind of test a Roblox game needs,
from a pure function to eight players in a live session, with the tooling around it: coverage,
a Studio plugin, and CI that runs Studio for you. This page says what is built, what comes next,
and how each piece fits.

Items marked **research** depend on an engine behaviour we have not proven yet. They are listed
so the design leaves room for them, not as promises.

## Today: 0.1

- End-to-end specs in real Studio sessions: 1 to 8 players, late joiners, leaving.
- Locators, auto-waiting actions through `VirtualInput`, retrying assertions.
- Tests on the server with the game's real state; client functions.
- The CLI: build, run in parallel, terminal, JUnit and JSON reports, `init` and `doctor`.
- `describe` blocks with their own hooks, `only` and `skip`.
- `playthrough test`: unit specs in Lune with the same API and scheduler as end-to-end specs.
- A self-test game, and unit specs that test Playthrough with its own `playthrough test`.

## Next: one framework for every level of test

| Level          | Runs in                                | Speed     | For                                   |
| -------------- | -------------------------------------- | --------- | ------------------------------------- |
| **Unit**       | Lune, no Roblox                        | ms        | Pure modules: formulas, parsing, config, migrations |
| **Integration**| Studio's server, no player windows; or Roblox's servers through Open Cloud | seconds | Services, DataStores, remotes, with the engine |
| **End-to-end** | Studio, with players                   | 15 s + tests | What a player sees and does        |

One API for all three: the same `Playthrough.spec`, `test` and `expect`.

- **Engine stand-ins for unit specs**: `playthrough test` runs pure code today; stand-ins for
  the few Roblox types and services pure code touches (`Vector3`, `CFrame`, `Instance` trees,
  `task`) let more of a game's modules be unit tested.
- **Server-only sessions** (`clients = 0`): integration specs without player windows, faster to
  start.
- **Open Cloud runs** (research): run server-only specs on Roblox's own servers with the
  Luau Execution API ([Open Cloud](https://create.roblox.com/docs/cloud)),
  so integration tests run on GitHub's hosted runners with no Studio at all.

## Next: works with the packages games use

Playthrough has no dependencies, and it stays that way: integrations are small optional
modules in the runtime that take your package's objects, so they work with whatever version you
installed. Each comes with a spec in the self-test.

| Package              | What Playthrough adds                                                                   |
| -------------------- | --------------------------------------------------------------------------------------- |
| **Fusion**           | Works today: Fusion builds instances. Recipes for test ids in components.              |
| **Charm / CharmSync**| `waitForAtom(atom, predicate)` on the server; read a client's synced state with a client function helper. |
| **Remo / remotes**   | Record what each client sends and receives, and assert on it: `expect(alice:remoteCalls("shop.buy")).toHaveLength(1)`. Fire intents directly to test server checks against a misbehaving client. |
| **ProfileStore / DataStores** | A clean, isolated save per session (Studio's mock stores), and seeding a player's data before they join. |
| **Promise**          | Await a promise in a test with a timeout.                                                |
| **TopbarPlus**       | Locators for top-bar icons (research: whether `VirtualInput` may click inside the top-bar area). |
| **Lune, Jest-Lua**   | Run existing Jest-Lua unit suites under `playthrough test`, so a project needs one runner. |

## Next: coverage

Line and branch coverage of the game's own code, measured during any kind of run, unit to
end-to-end.

- The CLI instruments the scripts in the test place (a Luau parser adds a counter at each
  statement); the game's files are never changed.
- Reports as **lcov** (VS Code's Coverage Gutters and every CI service read it), a summary in the
  terminal, an HTML report, and thresholds that fail a run (`--coverage-min 80`).
- In the Studio plugin, below.

The parser is the largest piece of work here: it must handle all of Luau's syntax, types
included, and keep line numbers exact.

## Next: the Studio plugin

A **Playthrough** panel in Studio, free on the Creator Store, for working on tests where the game
is:

- **Test explorer**: the spec files and tests in the open place, run one with a click (the plugin
  starts the session itself), see each result live, and jump from a failure to its line.
- **Coverage**: each script's coverage from the last run, and the uncovered lines one click away.
- **Locator picker**: point at an element in a running test client and get the best locator for
  it (`getByRole("button", { name = "Buy" })`), ready to paste.
- **Recorder** (research): play the game and get a spec of what you did.
- **Connected to the CLI**: `playthrough serve` shares results and coverage with the plugin over
  localhost, the way Rojo's plugin talks to `rojo serve`.

## Next: CI and runners

- **A GitHub Action**, `uses: BlockoutGames/playthrough@v0`: installs and runs, writes the
  results to the job summary, and marks each failing test on the pull request at its line.
- **A runner kit**: a script that turns a Windows machine into a Studio runner (the GitHub
  runner in the signed-in session, Studio, Rokit, power settings), checked by
  `playthrough doctor --runner`.
- **Pool-friendly runs**: shard spec files across several runner machines
  (`--shard 2/4`), and retry a failed file once to report flaky tests apart from failing ones.

## Later

- **Devices**: run a spec as a phone, a tablet or a console, with touch and gamepad input
  (research: what `VirtualInput` and Studio's device emulator allow from a script).
- **Screenshots and visual comparison** (research: capturing and reading pixels in a test session).
- **Traces**: a timeline of every action with the screen before and after, viewable after a
  failure, like Playwright's trace viewer.
- **World interfaces**: locators for `SurfaceGui`s, `BillboardGui`s, `ProximityPrompt`s and
  clicking parts in the 3D world.
- **Network conditions**: run a spec with lag and packet loss to test what players on a poor
  connection see.

## How to help

Each of these will be an issue with the design written out before the code. Comment there, or
start a discussion with what your game needs tested that Playthrough cannot test yet.
