# Contributing to Playthrough

Bug reports, test cases, documentation fixes, and code contributions are welcome. For usage
questions, larger ideas, and security reports, see [where to get help](SUPPORT.md).

## Set up a development checkout

Fork Playthrough, clone your fork, and create a branch from `main`. Install
[Rokit](https://github.com/rojo-rbx/rokit) and run these commands from the repository root.

```sh
rokit install
lune run check
```

`lune run check` runs formatting, lint, type checks, and unit specs. Use `lune run bundle` to
build the standalone CLI. Changes that affect execution in Studio should also be checked with
`lune run selftest`. The self-test needs a signed-in Roblox Studio installation on Windows or
macOS.

## Open a pull request

1. Keep the change focused. Add or update a unit spec in `tests/` for behavior changes. Use
   `fixtures/demo/e2e/` when a regression needs a real Studio session to reproduce.
2. Open a pull request against `main`. Link the relevant issue and describe what you verified,
   including any checks you could not run.
3. Follow the [Blockout Games Code of Conduct](https://github.com/BlockoutGames/.github/blob/main/CODE_OF_CONDUCT.md).
   A separate approval is required after the latest reviewable push, and review threads must be
   resolved before a squash merge.
