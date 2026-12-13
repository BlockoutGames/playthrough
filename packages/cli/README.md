# <img src="../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/cli

The `playthrough` command: a Lune program that `lune run bundle` turns into one executable
(Rokit installs it from GitHub Releases).

```text
src/
  main.luau       Dispatch and the generated help
  embedded.luau   The runtime's sources and the version, filled in by the bundler
  commands/       One module per command: run, test, list, serve, init (initialize.luau), doctor...
  config/         playthrough.toml: every setting (options.luau) and reading the file and environment
  specs/          Which spec files and tests run: finding them, --test and --last-failed,
                  --only-changed, and snapshot files
  studio/         Building the test place, finding and running Studio, the boot script, and
                  what `serve` answers the Studio plugin
  unit/           Running unit specs in Lune: the module loader, the runner, and the instance
                  tree from the sourcemap for specs that require by instance
  coverage/       --coverage: preparing files, the summary, and writing what [coverage] asks for
    instrument/   The Luau lexer, the statement finder and the instrumenter
    formats/      lcov, Cobertura and Istanbul's json-summary
    site/         The multi-page coverage site, its stylesheet and its script
  report/         The HTML report: the run as data, history, retries, source snippets, the page,
                  its stylesheet and script, and the trace page
  output/         The terminal report, JUnit XML, GitHub annotations and job summary, and how a
                  run ends (files, exit code)
  util/           The command line, completions, paths, globs, JSON, opening files, the icon
```

A command is a table: `name`, `usage`, `summary`, the `options` it reads (from
`util/args.luau`'s list) and `run(parsed) -> exit code`. Add it to `COMMANDS` in `main.luau`
and the help shows it; a flag a command does not list is refused.

Rules: modules require each other with relative string requires, and may require
`packages/runtime/src/Shared` (the bundler follows any relative require it can resolve to a
file). Anything that does not need Studio has a spec in `tests/cli/`, in the folder that matches its module's.
