# The HTML report

Every `playthrough run` and `playthrough test` writes an HTML report of the run to
`.playthrough/`, with `index.html` at the top. Open it with:

```bash
playthrough show-report
```

The report page is self-contained: it works offline and opens straight from disk, with no server,
so you can attach it to a CI run or send it to someone as a single file. A run with `--coverage`
adds its [coverage](coverage.md) to the same file, on the Coverage tab.

## What it shows

A sidebar lists the pages: Dashboard; Tests, Coverage (Overview and Files), Failures and Flaky;
Performance and History; and Environment, with counts beside them. Above them, a switch between
the unit, integration and end-to-end runs shows the levels the folder holds, and **Search**
(`Ctrl K`) jumps to any page, spec file, test or covered file. On a phone the sidebar is a menu.
**Download JSON** saves the run with its history; the theme button switches between the system's
colours, light and dark.

**Dashboard**, the page the report opens on:
- The pass rate, the number of tests, failures, flaky and skipped tests, the run's time and the
  line coverage, each with its change since the last run.
- The split by status as a bar, and what changed since the last run: new failures, tests still
  failing and tests fixed, each a link to those tests.
- The pass rate and the time of each kept run as charts.
- What needs attention: the new failures, the failing tests and the most unstable tests, each a
  short list linking to the test, or one "All clear" line when there is nothing; and the slowest
  tests.
- Every spec file with its worst result and its number of tests; click one for its tests.
- The coverage totals, and when and how the run ran.

**Tests.**
- The tests grouped under their spec files, each file with its counts and time; files with
  failures open first. **In** picks a spec folder or file to see only its tests.
- Filters for failed, flaky, passed and skipped tests, and for new failures and fixed tests.
- A search over test names, error messages and logs.
- Grouping by file, by describe block, or none, and sorting by run order, failures first,
  slowest first or name.
- Each test shows its last 10 results as a strip, and is marked when it is a new failure, still
  failing, fixed, flaky, retried or traced.
- A spec file that did not run shows why: it timed out, failed to load, or Studio quit.

Click a test to see the following. On a screen 1200 pixels wide or more it opens in a panel beside
the list, so the list stays where it was, and the panel scrolls on its own; on a smaller one it
opens as its own page.
- **The error.** When the message has both, expected and received are shown one above the other,
  with the part that differs marked. Snapshot mismatches show their diff, and the stack is listed
  frame by frame.
- **The source** around the failing line, as it was when the run ended, an **Open in editor**
  link (VS Code), and a **Coverage** link to the line in the file's coverage when it was measured.
- **Copy the command to run it again**: `playthrough run "<file>" --test "<name>"` for an
  end-to-end test, `playthrough test --integration` for an integration test, or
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

**Failures:** failures whose first lines match once numbers and paths are taken out are one
group, so 20 tests failing the same way show as one card, with the error, the source around the
failing line, and each test with its file and line.

**Flaky:** the tests that passed only on a retry in this run, and those that changed between
passing and failing across the kept runs, with how often.

**Performance:** the run's time, the average and median test, the time per run, the slowest tests
against their average time in earlier runs, and the slowest spec files.

**History**, from the last 30 runs:
- The pass rate, the tests per run by status, and the time per run as charts. Hover over or tab
  to a run to see its numbers.
- Every kept run as a table, the same numbers without hovering.
- **Compare with an earlier run:** pick any kept run to see the totals then and now, and the
  tests added, removed, newly failing, fixed, and much slower or faster.

**Coverage**, with `--coverage` or `[coverage] enabled = true` (until a run measures it, the page
says how):
- **Overview:** lines, functions and branches with their change since the last run, the files
  fully covered and below the minimum, the minimums met or missed, the trend of the kept runs,
  the files by line coverage, the biggest gaps, and a comparison with any earlier run.
- **Files:** one table of the folders and files, each folder with its files' totals; sort by
  lines, functions, branches or lines not run, and filter by path. Open a file for its functions
  and its source, the lines not run tinted with a coloured edge and branch arms marked; `n` and
  `p` step through the lines not run. From 1200px wide the file opens beside the table.
- When a run didn't measure coverage, the page shows the last run that did, marked with its date.
- Without `"html"` in `[coverage] formats` the page shows the totals and the trend only. See
  [Coverage](coverage.md).

**Environment:** when and how long the run took, the workers, retries and shards, Playthrough's
and Lune's versions, the system, the commit and branch, and the CI job.

**Keyboard:** `Ctrl K` searches everything, `1` to `8` go to a page, `/` searches the page, `j`
and `k` move to the next and previous test or file, `n` and `p` to the next and previous lines
not run in a file, `f` shows only the failures, `Esc` closes the open test or file, and `?` lists
the shortcuts.

The address keeps the view, the filters, the search, the grouping, the sort and the open test or
file, so a link opens the report where you left it, and links to the report before its redesign
still work. The page prints without its controls, every test listed, and follows the system's
reduced motion setting.

## Every level together

Each level (unit, integration, end-to-end) keeps its latest run in the same folder, so the
report shows them all, with a switch at the top. Each keeps its own history.

```text
.playthrough/
  index.html            the report
  coverage/             lcov.info, cobertura.xml, coverage-summary.json and summary.md, with --coverage
  trace.html            each failed test's commands and screens, with --trace
  data/unit.json        the latest run of each level
  data/integration.json
  data/end-to-end.json
  data/history.json     the last 30 runs of each, with their coverage
  work/                 what Playthrough builds and runs from: test places, boot scripts, logs
```

The history is kept for as long as the folder is, so keep `.playthrough/` between runs for the
trend to grow. `playthrough init` adds the folder to `.gitignore`.

To write the report somewhere else, use `report = "folder"` in `playthrough.toml`, or `--report <folder>`
on `run`, `test` and `merge-reports`.

## Shards: merging reports

When spec files are split across machines with `--shard`, each machine writes a report of its own
part. `playthrough merge-reports` joins them into one:
- The results of every shard, side by side.
- The coverage of all of them, with each line's runs added up, on the Coverage tab and in a
  fresh `coverage/` folder (lcov.info and the rest).
- The time of the slowest shard, since the shards run at the same time.

```bash
playthrough merge-reports shard-1 shard-2 shard-3
playthrough merge-reports all-shards/   # a folder holding each shard's report folder
playthrough show-report
```

Each path can be a report folder, a folder of report folders, or one `data/*.json` file. Other
JSON inside a folder is passed over. Merging adds one run to the history of the folder it writes
to. See [Continuous integration](ci.md#several-machines) for a workflow that does this.
