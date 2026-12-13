# Questions

## What does Playthrough test?

A Roblox game at three levels, with one API: pure logic in Lune (unit), the game's server with
no players (integration), and real players in Studio sessions, clicking and typing (end-to-end).
[Test levels](guide/levels.md) explains which to use for what.

## Do I need to change my game?

Mostly not. Locators find elements by their text, role or name, as a player sees them. Three
things help:

- **Test ids** on elements with no stable text, as a `TestId` attribute
  ([Getting started](guide/getting-started.md#_4-give-your-interface-something-to-find)).
- **The test DataStores**, picked in the one place the game opens its stores
  ([Saves](recipes/saves.md)).
- **ProfileStore's mock**, if the game uses ProfileStore ([Packages](guide/packages.md)).

## Does it run on a live server?

No. End-to-end tests drive players with `VirtualInput`, which exists only in Studio. Every
session is a local Studio session with a test place built from your project, so a test never
touches live players or live DataStores.

## Which systems does it run on?

Windows and macOS, where Studio runs. On Windows, Studio runs out of sight on a desktop of its
own; on macOS its windows show, so leave the machine alone while end-to-end tests run. Unit specs
run anywhere Lune does, Linux included.

## Can it test phones and controllers?

Not yet. `VirtualInput` sends mouse, keyboard, text and pointer gestures, but no touch or gamepad
events, so every player plays as a desktop player. [Accessibility checks](reference/api/expect.md#accessibility)
still catch touch targets that are too small. The [Roadmap](roadmap.md#later) tracks it.

## How long does a run take?

Unit specs take milliseconds each. An integration worker starts one Studio and runs its spec files
on that server, about 12 seconds for five files. An end-to-end spec file starts its own Studio
session, so it costs tens of seconds, mostly Studio starting. Use `--workers` to run several at
once, and [A fast feedback loop](recipes/fast-loop.md) to run only what changed.

## Can I keep my Jest-Lua or TestEZ specs?

Yes. Playthrough runs them as they are, with their own `expect` and matchers. See
[Jest-Lua](migrating/jest.md) and [TestEZ](migrating/testez.md).

## Does it work with Rojo, Argon and Wally?

Yes. The test place is built with Rojo or Argon (`builder` in `playthrough.toml`), and Wally
packages are required the way the game requires them. Some packages need care in tests:
[Packages](guide/packages.md).

## Can it run in CI?

Yes, on a machine that can run Studio: a Windows or macOS runner, signed in to Roblox, in a
desktop session. The GitHub Action annotates failures, writes a job summary and splits files
across machines. [Continuous integration](tools/ci.md) has the setup.

## Can an AI agent write and run the tests?

Yes. `playthrough mcp` gives agents tools to list, run and read tests, and the agent skill teaches
them the API. See [AI agents](tools/ai.md).

## How do I find security holes?

[Lock down your remotes](recipes/exploits.md): `fuzzServer` fires each remote with the arguments a
modified client would send, and fails when the server errors or hands out what it should not.

## What does it cost?

Nothing. Playthrough is open source under the MIT license.
