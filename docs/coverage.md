# Coverage

Which lines of your game ran during a test run. Add `--coverage` to either command:

```bash
playthrough test --coverage    # unit specs in Lune
playthrough run --coverage     # end-to-end specs in Studio: the server and every player
```

After the test report, the terminal shows each file's line coverage, how many of its functions
were called at least once, how many branches were taken, and the lines that never ran:

```text
Coverage
  File                          Lines  Functions   Branches  Missed
  -------------------------------------------------------------------------------
  src/client/Shop.client.luau   92.3%        7/8      11/14  41-44
  src/server/Shop.server.luau  100.0%        5/5        6/6
  src/shared/Price.luau         71.4%        3/4        2/5  18, 30-31
  -------------------------------------------------------------------------------
  All files                     90.1%      15/17      19/25  164/182 lines
```

and writes two files to `coverage/`:

| File          | For                                                                              |
| ------------- | -------------------------------------------------------------------------------- |
| `lcov.info`   | The standard format: Codecov, Coveralls, SonarQube, and editor gutters such as VS Code's **Coverage Gutters** read it. |
| `index.html`  | A page to read in a browser: files worst first, each file's source with the lines that ran in green and those that did not in red, and how many times each ran. |

## What is measured

The files under the `coverage` paths in `playthrough.toml` (default `["src"]`), except spec
files (`*.spec.luau`, `*.e2e.luau`) and installed packages (anything under `_Index`). A file no
test loads still counts, at 0%, so an untested module shows up instead of hiding.

A **line** is covered when a statement on it ran at least once. Lines with no statement (blank
lines, comments, `end`, type declarations) are not counted either way. A `local function` or
`function M.name()` line counts when the function is defined, usually when the module loads;
the statements inside it count only when it is called.

A **branch** is one arm of an `if` statement: the `then` block, each `elseif`, and the `else`.
An `if` with no `else` still has two branches, so a check that was never false shows as a branch
not taken even when every line ran. In `lcov.info` (`BRDA`) a branch of an `if` that never ran
reads `-`. The two sides of `and`/`or` and of an if-expression are not counted yet.

## Thresholds

```toml
coverage = ["src/shared", "src/server"]
coverageThreshold = 80     # a run with --coverage below 80% exits with 1
coverageDir = "coverage"
```

The threshold applies to the total. The test results still decide the exit code first: a
failing test exits with 1 whatever the coverage.

## In CI

Upload `coverage/lcov.info` to your coverage service, or keep `coverage/` as an artifact so the
HTML page is a click away from the run:

```yaml
- run: playthrough test --coverage --junit unit.xml
- uses: actions/upload-artifact@v4
  if: always()
  with:
    name: coverage
    path: coverage/
```

## How it works

Neither Roblox nor Lune can report which lines ran, so Playthrough rewrites the code it runs.
A Luau parser in the CLI finds where every statement starts (types, generics, if-expressions and
string interpolation included) and puts a counter before it **on the same line**, so line
numbers in errors and failure reports do not move. Your files are never changed:

- `playthrough test` loads the instrumented copy in place of the file.
- `playthrough run` swaps the source of each script in the test place (`.playthrough/test.rbxl`),
  using Rojo's sourcemap to find which script came from which file. At the end of each spec
  file the server collects its own counters and asks every player still in the test for theirs.

A file that cannot be instrumented (one already at Luau's limit of 200 locals gets a slower
form that needs none; one that is not valid Luau is skipped) is reported with a warning and left
as it is. Counting costs a table write per statement, so code under coverage runs a little
slower; timing-sensitive tests may want a larger `timeout`.

`lune run corpus -- <folder>` in this repository instruments every file under a folder and
checks each still compiles with the same line count; it has been run over more than 27,000
files of real games and packages.
