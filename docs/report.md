# The HTML report

Every `playthrough run` and `playthrough test` writes an HTML report of the run to
`.playthrough/`, with `index.html` at the top. Open it with:

```bash
playthrough show-report
```

The report page is self-contained: it works offline and opens straight from disk, with no server,
so you can attach it to a CI run or send it to someone as a single file. A run with `--coverage`
adds the [coverage report](coverage.md) beside it, opened from the Coverage tab.

## What it shows

**Tests.** Every spec file and its tests, with each test's status and time.
- Filters for passed, failed, flaky and skipped tests, and a search box (press `/` to jump to it).
- A spec file that did not run shows why: it timed out, failed to load, or Studio quit.
- A file that ran more than once with `--retries` says so.

Click a test to see:
- **The error**, with the spec line it came from.
- **The player's screen** when it failed, as text.
- **The trace**, when the test was traced (`--trace` or `trace = true` in its spec): each command
  the test sent. Step through them with the buttons or the arrow keys, and see the player's
  screen after each one. The failed command opens first.
- **Steps**, each with its time drawn as a bar.
- **Errors and warnings the game logged** during the test, from the server and from each client.
- **Its last runs**, as a strip of results from the history.

**Coverage**, with `--coverage`.
- Lines, functions and branches for the whole run.
- Every measured file, worst first.
- Each file's source, with how many times each line ran, missed lines in red, every function's
  calls, and the lines where a branch was never taken.

**Insights**, from the history of the last 30 runs.
- **Tests per run:** a bar for each run, split by status.
- **Time per run.**
- **Flakiest tests:** tests that passed only after a retry, or switched between passing and
  failing across runs.
- **Slowest tests** in this run, with their average time over recent runs.
- **Slowest spec files.**

Each chart can also be shown as a table, and you can hover over or tab to a run to see its numbers.

The address keeps the view, the filter and the open test, so a link opens the report where you
left it.

## End-to-end and unit together

`playthrough run` and `playthrough test` each keep their latest run in the same folder, so the
report shows both, with a switch at the top. Each keeps its own history.

```text
.playthrough/
  index.html            the report
  coverage/             the coverage report of the last run with --coverage
  trace.html            each failed test's commands and screens, with --trace
  data/end-to-end.json  the latest playthrough run
  data/unit.json        the latest playthrough test
  data/history.json     the last 30 runs of each
  work/                 what Playthrough builds and runs from: test places, boot scripts, logs
```

The history is kept for as long as the folder is, so keep `.playthrough/` between runs for the
trend to grow. `playthrough init` adds the folder to `.gitignore`.

To write the report somewhere else, use `report = "folder"` in `playthrough.toml`, or `--report
<folder>` on `run`, `test` and `merge-reports`.

## Shards: merging reports

When spec files are split across machines with `--shard`, each machine writes a report of its own
part. `playthrough merge-reports` joins them into one:
- The results of every shard, side by side.
- The coverage of all of them, with each line's runs added up.
- The time of the slowest shard, since the shards run at the same time.

```bash
playthrough merge-reports shard-1 shard-2 shard-3
playthrough merge-reports all-shards/   # a folder holding each shard's report folder
playthrough show-report
```

Each path can be a report folder, a folder of report folders, or one `data/*.json` file. Other
JSON inside a folder is passed over. Merging adds one run to the history of the folder it writes
to. See [Continuous integration](ci.md#several-machines) for a workflow that does this.
