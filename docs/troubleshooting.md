# Troubleshooting

Start with `playthrough doctor`: most problems show up there. Run with `--keep` to keep each spec
file's boot script and Studio log in `.playthrough/work/`.

## A spec file "did not run"

**"Studio exited without a result."** Studio started but the session never reported. Run with
`--keep` and search the log for `Error`. Common causes:

- Studio is not signed in, or is waiting on a dialog (an update, a sign-in prompt). Open Studio by
  hand once and clear it.
- The game's own server code errored before the harness started. The log shows it.

**"only 0 of 1 clients joined."** A client never reported ready. A script error in the client
harness or in the game's client startup is the usual reason; look for `Error` lines from
`StudioPlayer_` in the log.

**"timed out after 300s."** Raise `timeout` under `[run]` in `playthrough.toml`, or pass `--timeout`. Studio's
first start after an update can take a minute.

**A server-only spec (`clients = 0`) times out.** Studio drops the arguments of a Run session
asked for before the opened place is idle, and that session never ends. Playthrough waits three
seconds before asking; on a slow machine, or with another Studio busy, that may be too short.
Run the file again; if it keeps happening, open an issue with the `--keep` log.

**"the spec module does not return Playthrough.spec(...)."** The file must end with
`return Playthrough.spec(...)`.

## An action fails

**"is covered by …"** Something is drawn over the element at its centre. If it is a loading
screen or a modal, wait for it first: `expect(loadingScreen).toBeHidden()`. If it is part of
your layout, the player cannot click there either.

**"a Roblox interface is over this point."** Roblox's top bar, chat or a menu covers the
element. Tests cannot click Roblox's interface. Move the element, or keep it clear of the top bar.

**"turned away from the camera" / "is behind …" / "farther than … MaxDistance."** The element is
on a `SurfaceGui` or a `BillboardGui` the camera cannot see from where the player stands. Move
the character (`moveTo`) or the camera first, as a player would.

**"3 elements match …"** Make the locator specific: search inside a parent locator, add
`{ exact = true }`, use a test id, or choose with `nth`, `first` or `last`.

**"has Visible = false" / "is disabled."** The element (or an ancestor) is hidden or
disabled. If it should be ready by now, the game may be slower than `actionTimeout`: raise it, or
pass `{ timeout = 15 }` to the one action.

**Not sure what happened before the failure?** Run with `--trace`, then `playthrough show-report`
and open the test: step through every command it sent, with the screen after each. The same
trace is in `.playthrough/trace.html`.

## A test passes alone but fails in the suite

Tests in a file share one session. An earlier test left the screen or the server in a different
state. Reset what the test depends on in `beforeEach`, or give the test what it needs at its
start.

## Clicks sometimes do nothing

- **Something used the mouse.** With `--headed`, and on macOS, real input on a test window
  moves the same pointer. Leave the machine alone while tests run, or run without `--headed` on
  Windows.
- **The game ignores fast input.** A debounce or a cooldown in the game can swallow a second
  click made right after the first. Assert the result of the first before the second.

## `--watch` does not rerun a spec

Watch reruns a spec file when it changes, or when its `require` names a module that changed. A
spec that reaches the code another way, such as through `ReplicatedStorage` at run time in an
end-to-end spec, is not linked to that module: rerun it by hand, or require the module in the spec.
An edit to `playthrough.toml` needs a restart of the watch.

## `fuzzServer` reports a remote that is safe

- **A stat changes on its own.** Time played, a regenerating stamina bar or a round timer
  changes the player's attributes while the fuzzer fires. Point `unchanged` at what the remote may
  not touch, or pass `unchanged = false` to check for errors only.
- **The remote is meant to change something.** A `Collect` that pays a coin per fire, by design,
  is reported, because a modified client can fire it as often as it likes. If that is fine,
  `unchanged` should watch something else; if not, rate-limit it on the server.

## `expectNoLeaks` fails on something that is cleaned up later

The count is taken a second after the last round. Cleanup that waits longer (`Debris` with a long
lifetime, a slow fade) looks like a leak: raise `settle`. A cache that fills once and stops is
not a leak: raise `warmup` so it fills before the first count.

## A property test fails once and then passes

Without a seed, every run draws new inputs, so a rare failing input may not come up again. The
failure printed its seed: pass it as `{ seed = ... }` to repeat that run while you fix it.

## Studio does not start

- `Roblox Studio was not found`: install it, or set `studio` in `playthrough.toml` or
  `PLAYTHROUGH_STUDIO`.
- On a CI runner, the runner must run in a signed-in desktop session, not as a service. See
  [Continuous integration](tools/ci.md).

## Still stuck

Open an issue with the spec, the output, and the Studio log from `--keep`.
