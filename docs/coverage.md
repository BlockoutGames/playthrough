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

and writes the coverage report to `.playthrough/coverage/`, the Coverage tab of the
[HTML report](report.md):

| File                    | For                                                                    |
| ----------------------- | ---------------------------------------------------------------------- |
| `index.html`            | The overview: lines, functions and branches with their change since the last run, the trend over the last 30 runs, a comparison with any earlier run (the files that went up, down, appeared or went away), how files spread across coverage, the biggest gaps, and the folders. |
| `files.html`            | Every file in one table, sortable by any column and filtered as you type. |
| `<folder>/index.html`   | Each folder: its totals and change, and what is in it.                |
| `<folder>/<file>.html`  | Each file: its functions and how often each was called, and its highlighted source with every line marked run, not run, or run with a branch arm never taken, how many times it ran, and each `if`'s arms. `n` and `p` step through the lines not run. |
| `lcov.info`             | The standard format: Codecov, Coveralls, SonarQube, and editor gutters read it. |
| `cobertura.xml`         | Cobertura: GitLab, Azure DevOps and Jenkins coverage views read it.     |
| `coverage-summary.json` | Istanbul's summary: totals per file, for badges and bots.             |
| `summary.md`            | The totals and what changed since the last run, in Markdown, for a pull request comment. |

The pages open straight from disk. `_playthrough/` beside them holds their style, script and the
run history; keep the folder between runs for the trend and the comparison to grow.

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
reads `-`.

`and`, `or` and if-expressions are branches too. Each `and` and `or` has two: the right side
running, and the left side deciding alone (`a and b` with `a` false, `a or b` with `a` true), so
a default that was never used (`options.speed or 16`) shows. An if-expression has one per
result. Counting them never changes a value: each side is wrapped in a call that returns it
unchanged, on the same line.

## Thresholds

```toml
[coverage]
include = ["src/shared", "src/server"]
exclude = ["src/**/Generated/**"]
lines = 80         # a run with --coverage below 80% of lines exits with 1
functions = 70     # and below 70% of functions called
branches = 60      # and below 60% of branch arms taken
perFile = 40       # and when any one file is below 40% of its lines
# folder = "coverage"                 # the files somewhere other than .playthrough/coverage
# formats = ["html", "lcov"]          # only some of the files
# expressions = false                 # count only if statements as branches
```

Each minimum is checked on its own, and each one missed is printed with the setting to change.
The test results still decide the exit code first: a failing test exits with 1 whatever the
coverage. Every `[coverage]` setting is in [Configuration](configuration.md#coverage).

## In CI

Upload `.playthrough/coverage/lcov.info` to your coverage service, or keep `.playthrough/` as an
artifact so the report is a click away from the run:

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
- `playthrough run` swaps the source of each script in the test place (`.playthrough/work/test.rbxl`),
  using Rojo's sourcemap to find which script came from which file. At the end of each spec
  file the server collects its own counters and asks every player still in the test for theirs.

A file that cannot be instrumented (one already at Luau's limit of 200 locals gets a slower
form that needs none; one that is not valid Luau is skipped) is reported with a warning and left
as it is. Counting costs a table write per statement, so code under coverage runs a little
slower; timing-sensitive tests may want a larger `timeout`.

`lune run corpus -- <folder>` in this repository instruments every file under a folder and
checks each still compiles with the same line count; it has been run over more than 27,000
files of real games and packages.
