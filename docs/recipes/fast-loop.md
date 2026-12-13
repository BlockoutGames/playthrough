# A fast feedback loop

A full suite takes minutes once it has end-to-end specs. While you work you need only the tests
your change can break, in seconds. This recipe sets that up.

## Keep the logic in unit specs

The fastest test never starts Studio. Prices, cooldowns, inventories, damage and save formats are
plain Luau: test them in unit specs, which run in Lune in milliseconds. Keep end-to-end specs for
what needs a player: the interface, input, and the client and server talking.
[Test levels](../guide/levels.md) has the full split.

## Watch while you edit

```bash
playthrough test --watch
```

It runs once, then waits. Each save runs again only the spec files it touches: a spec you changed,
and every spec whose `require` names a module you changed. Ctrl+C stops it. An edit to
`playthrough.toml` needs a restart.

Pick the levels you want watched, to keep each run short:

```bash
playthrough test --unit --watch          # only unit specs, no Studio
playthrough test --unit --integration --watch
```

## Run only what a branch changed

Before you push, run the specs your branch touches, at every level:

```bash
playthrough test --only-changed=main
```

[Git hooks](../tools/git.md) run the changed unit specs before each commit, and every unit spec
before each push.

## Go back to what failed

After a failing run, fix the code and rerun only the failures:

```bash
playthrough test --last-failed
```

Narrow further by name with `--grep`, or to one test with `--test "shop › buys a sword"`.

## Run Studio levels side by side

Integration and end-to-end specs can run in several Studio instances at once:

```bash
playthrough test --integration --e2e --workers 4
```

Each worker is a full Studio. Raise the number while your machine keeps up; memory usually runs out
first. Set the default with `workers` under `[studio]` in `playthrough.toml`.

## From the editor

The [VS Code extension](../tools/vscode.md) runs a test or a file from the Testing view, and shows
each failure at its line. The [Studio plugin](../tools/plugin.md) runs specs against the game you
have open in Studio, with no place to build, so a run starts in seconds.

## See also

- [`playthrough test`](../reference/cli.md#playthrough-test) and every option it takes.
- [Continuous integration](../tools/ci.md), for the full suite on every push.
