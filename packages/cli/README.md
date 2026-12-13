# <img src="https://raw.githubusercontent.com/BlockoutGames/playthrough/main/docs/assets/icon-128.png" width="32" align="top" alt=""> packages/cli

The `playthrough` command: a Lune program that `lune run bundle` turns into one executable
(Rokit installs it from GitHub Releases).

```text
src/
  main.luau       Dispatch and the generated help
  embedded.luau   The runtime's sources and the version, filled in by the bundler
  commands/       One module per command: run, test, serve, init (initialize.luau), doctor
  project/        playthrough.toml, finding spec files, building the test place
  studio/         Finding and running Studio, the boot script, reading results from its log,
                  and what `serve` answers the Studio plugin
  unit/           Running unit specs in Lune: the module loader, the runner, and the instance
                  tree from the sourcemap for specs that require by instance
  report/         The terminal report, JUnit XML, GitHub annotations and job summary, and how a
                  run ends (files, exit code)
  coverage/       --coverage: the Luau lexer and statement finder, the instrumenter, the
                  summary, lcov and HTML reports
  util/           The command line and paths
```

A command is a table: `name`, `usage`, `summary`, the `options` it reads (from
`util/args.luau`'s list) and `run(parsed) -> exit code`. Add it to `COMMANDS` in `main.luau`
and the help shows it; a flag a command does not list is refused.

Rules: modules require each other with relative string requires, and may require
`packages/runtime/src/Shared` (the bundler follows any relative require it can resolve to a
file). Anything that does not need Studio has a spec in `tests/cli/`.
