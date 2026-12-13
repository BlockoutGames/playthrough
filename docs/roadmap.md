# Roadmap

Playthrough's aim is one free, open toolkit that covers every kind of test a Roblox game needs,
from a pure function to eight players in a live session, with the tooling around it: coverage,
a Studio plugin, and CI that runs Studio for you. This page says what is built, what comes next,
and how each piece fits.

Items marked **research** depend on an engine behaviour we have not proven yet. They are listed
so the design leaves room for them, not as promises.

## Today: 0.1

- End-to-end specs in real Studio sessions: 1 to 8 players, late joiners, leaving.
- Server-only sessions (`clients = 0`): integration specs with no player windows.
- Locators, auto-waiting actions through `VirtualInput`, retrying assertions.
- Tests on the server with the game's real state; client functions.
- The CLI: build, run in parallel, terminal, JUnit and JSON reports, `init` and `doctor`.
- `describe` blocks with their own hooks, `only` and `skip`.
- `playthrough test`: unit specs in Lune with the same API and scheduler as end-to-end specs.
- A self-test game, and unit specs that test Playthrough with its own `playthrough test`.
- Line coverage on both commands: terminal table, lcov, HTML report, threshold.
- Network conditions: a spec on 3G, 4G, Wi-Fi or a latency of its own.
- Traces: a failed test's commands with the screen after each, as an HTML page.
- The HTML report: every run's results, traces, logs and coverage in one page, with the trend,
  flaky tests and slow tests over recent runs, and CI shards merged ([HTML report](report.md)).
- The world: walking, `ProximityPrompt`s, clicking parts, `SurfaceGui`s and `BillboardGui`s.
- Remote events: what clients sent and what the server sent back; firing remotes as a modified client.
- CI: a GitHub Action, failures annotated on their line, a job summary, `--shard` and `--retries`
  with flaky tests reported.
- Rojo or Argon; an agent skill for Claude Code, Codex and other agents.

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
| **Charm / CharmSync**| Works today: atoms are functions, so `expect.poll` reads them ([Packages](packages.md)). |
| **Remo / remotes**   | Remote events are recorded and can be fired from a client today ([Remote events](api.md#remote-events)). Next: Remo's names (`"shop.buy"`) instead of instance names, and recording remote functions. |
| **ProfileStore / DataStores** | In-memory DataStores per session, seeded by a spec's `dataStores` ([Saves](api.md#saves)); ProfileStore through `ProfileStore.Mock` ([Packages](packages.md)). Next: ordered stores for leaderboards. |
| **Promise**          | Works today: `promise:timeout(n):expect()` in a test ([Packages](packages.md)).          |
| **TopbarPlus**       | Locators for top-bar icons (research: whether `VirtualInput` may click inside the top-bar area). |
| **Lune, Jest-Lua**   | Existing Jest-Lua suites run unchanged under `playthrough test` ([Jest-Lua](jest.md)). Next: snapshots and fake timers. |

## Next: more coverage

Line, function and branch coverage ship today ([Coverage](coverage.md)); branches are the arms of
`if` statements. Next: branches of `and`/`or` and if-expressions, coverage in pull request
comments and annotations, and coverage in the Studio plugin, below.

## The Studio plugin

The **Playthrough** panel ships today ([Studio plugin](plugin.md)): `playthrough serve` and the
panel list the spec files, run one or all in the open Studio with a click, and show each test's
result there and in the terminal. Next:

- **Test explorer**: each test as its own row, run one test, and jump from a failure to its line.
- **Creator Store**: publish the plugin so it installs with a click.
- **Coverage**: each script's coverage from the last run, and the uncovered lines one click away.
- **Locator picker**: point at an element in a running test client and get the best locator for
  it (`getByRole("button", { name = "Buy" })`), ready to paste.
- **Recorder** (research): play the game and get a spec of what you did.

## CI and runners

The runner kit ships today ([Continuous integration](ci.md#the-runner-kit)): `runner/setup.ps1`
turns a Windows machine into a Studio runner, and `playthrough doctor --runner` checks it from a
job. Next: the same script for macOS.

## Later

- **Devices**: run a spec as a phone, a tablet or a console. `VirtualInput` sends mouse, keys,
  text and pointer gestures (wheel, pan, pinch) but no touch or gamepad events, so this waits on
  the engine (research: Studio's device emulator from a script, for screen sizes alone).
- **Screenshots and visual comparison** (research: capturing and reading pixels in a test session).
- **Visual traces**: pictures of the screen in traces (they ship today as text outlines).

## How to help

Each of these will be an issue with the design written out before the code. Comment there, or
start a discussion with what your game needs tested that Playthrough cannot test yet.
