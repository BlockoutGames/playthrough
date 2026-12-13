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

The page has three tabs, Tests, Coverage and Insights, and a switch between end-to-end and unit
runs when the folder holds both. **Download JSON** saves the run with its history; the theme
button switches between the system's colours, light and dark.

**The summary**, at the top of Tests and Insights:
- The pass rate, the number of tests, failures, flaky tests and the run's time, each with its
  change since the last run.
- The split by status as a bar.
- What changed since the last run: new failures, tests still failing and tests fixed, each a
  link to those tests.

**Tests.**
- A tree of the spec folders and files with their test and failure counts. Click one to see
  only its tests.
- Filters for failed, flaky, passed and skipped tests, and for new failures and fixed tests.
- A search over test names, error messages and logs.
- Grouping by file, by describe block, or none, and sorting by run order, failures first,
  slowest first or name.
- Each test shows its last 10 results as a strip, and is marked when it is a new failure, still
  failing, fixed, flaky, retried or traced.
- A spec file that did not run shows why: it timed out, failed to load, or Studio quit.

Click a test to see:
- **The error.** When the message has both, expected and received are shown one above the other,
  with the part that differs marked. Snapshot mismatches show their diff, and the stack is listed
  frame by frame.
- **The source** around the failing line, as it was when the run ended, and an **Open in
  editor** link (VS Code).
- **Copy the command to run it again**: `playthrough run "<file>" --test "<name>"`, or
  `playthrough test` for a unit test.
- **Attempts**, with `--retries`: what each earlier attempt did, with its error.
- **The player's screen** when it failed, as text.
- **The trace**, when the test was traced (`--trace` or `trace = true` in its spec): each command
  the test sent. Step through them with the buttons or the arrow keys, and see the player's
  screen after each one. The failed command opens first.
- **Steps** as a waterfall: each step's bar starts where the one before it ended.
- **What the game logged** during the test, from the server and each client, with filters for
  errors, warnings and the source, and a search.
- **History**: its result in each kept run; when a failing test first failed and how many runs
  in a row it has failed; how often it was unstable (flaky, or the opposite of its run before);
  and its time per run.

**Coverage**, with `--coverage`: opens the [coverage report](coverage.md).

**Insights**, from the history of the last 30 runs:
- **Failures by error:** failures whose first lines match once numbers and paths are taken out
  are one group, so 20 tests failing the same way show as one line.
- **Trends:** the pass rate, the tests per run by status, and the time per run. Hover over or
  tab to a run to see its numbers; each chart can also be shown as a table.
- **Flaky tests:** the tests that passed only on a retry in this run, and those that changed
  between passing and failing across the kept runs, with how often.
- **Slowest tests**, against their average time in earlier runs, and **slowest spec files**.
- **Compare with an earlier run:** pick any kept run to see the totals then and now, and the
  tests added, removed, newly failing, fixed, and much slower or faster.
- **Environment:** when and how long the run took, the shards merged, Playthrough's and Lune's
  versions, the system, the commit and branch, and the CI job.

**Keyboard:** `/` searches, `j` and `k` move to the next and previous test, `f` shows only the
failures, `Esc` goes back to the list, and `?` lists the shortcuts.

The address keeps the view, the filters, the search, the grouping, the sort and the open test,
so a link opens the report where you left it. The page prints without its controls, and follows
the system's reduced motion setting.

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
