# src/cli

The `playthrough` command: a Lune program that `lune run bundle` turns into one executable
(Rokit installs it from GitHub Releases).

| Module          | Owns                                                                          |
| --------------- | ----------------------------------------------------------------------------- |
| `main.luau`     | Commands (`run`, `init`, `doctor`, `help`), workers and exit codes            |
| `args.luau`     | Parsing the command line                                                      |
| `config.luau`   | Reading and checking `playthrough.toml`                                       |
| `discover.luau` | Finding `*.e2e.luau` files                                                    |
| `place.luau`    | Building the test place with Rojo and adding the harness                      |
| `boot.luau`     | The script Studio runs, and reading the result back out of Studio's log      |
| `studio.luau`   | Finding Studio, running it with a timeout, finding its session log            |
| `report.luau`   | The terminal report, JUnit XML                                                |
| `paths.luau`    | Path helpers that work on Windows and macOS                                   |
| `embedded.luau` | The runtime's sources and the version, filled in by the bundler               |

Rules: modules require each other only as `require("./name")` (the bundler inlines exactly that
form). Anything that does not need Studio or the file system has a spec in `tests/cli/`.
