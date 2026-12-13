# Continuous integration

Unit specs (`playthrough test`) run anywhere, GitHub's hosted runners included. End-to-end specs
(`playthrough run`) drive real Roblox Studio, so they need a machine where Studio is installed,
signed in, and able to open windows: a **self-hosted runner** you control.

## The GitHub Action

`BlockoutGames/playthrough` is also an action: it installs the `playthrough` executable for the
runner's system from this repository's releases and runs the command you give it.

```yaml
# .github/workflows/test.yml
name: test

on: [push, pull_request]

jobs:
  unit:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      pull-requests: write # for the coverage comment
    steps:
      - uses: actions/checkout@v4
      - uses: BlockoutGames/playthrough@v0
        with:
          args: test --coverage --junit unit.xml
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: unit-report
          path: |
            .playthrough/
            !.playthrough/work/
```

| Input               | Default  | Meaning                                                      |
| ------------------- | -------- | ------------------------------------------------------------ |
| `args`              | `test`   | The command and its options, as on the command line.          |
| `version`           | `latest` | A release tag such as `v0.2.0`. Pin one for repeatable runs.  |
| `working-directory` | `.`      | The project folder, where `playthrough.toml` is.              |
| `coverage-comment`  | `true`   | On a pull request, post the coverage summary as one comment that each run updates. |
| `coverage-summary`  | `.playthrough/coverage/summary.md` | The summary it posts, relative to `working-directory`. |

The coverage comment needs `pull-requests: write`. A pull request from a fork gets a read-only
token, so there the step warns and the job goes on.

Projects that pin their tools with Rokit can instead `rokit add BlockoutGames/playthrough` and run
`playthrough` after `rokit install`; the results look the same.

## What a run shows on GitHub

Inside GitHub Actions, Playthrough adds two things by itself:

- **Annotations.** Each failed test is an error on its spec file and line, shown on the run's
  page and in the pull request's **Files changed**, with the failure message.
- **A job summary.** The totals and a table of failures, and with `--coverage` the coverage
  total and the files below 100%, on the job's summary page.

Upload `.playthrough/` as an artifact to keep the [HTML report](report.md) of each run, without
`.playthrough/work/` (the test places Playthrough built, which are large).
Download it and open `index.html`, or run `playthrough show-report <folder>`. JUnit (`--junit`) and
JSON (`--json`) files are still written for any other tool.

## The runner kit

On Windows, [`packages/runner/setup.ps1`](../packages/runner/setup.ps1) does the setup below in one go. Install
Roblox Studio and sign in with the CI account first, then, signed in as that Windows user, in a
PowerShell window opened with **Run as administrator**:

```powershell
# It asks for the token: your repository's Settings > Actions > Runners > New self-hosted runner.
.\setup.ps1 -Url https://github.com/you/your-game
```

It checks that Studio is installed, installs Rokit if it is missing, downloads the GitHub
Actions runner to `C:\actions-runner` (open only to that user, SYSTEM and Administrators, so
no other account can change what the runner starts; it stops if that folder already exists
and is not locked that way) and registers it with the label `studio` (not as a
service), adds a scheduled task that starts the runner when the user logs on, and turns off
sleep and the screen saver's lock. `-DryRun` shows each step without changing anything;
`-Labels` and `-RunnerFolder` change the defaults. Automatic sign-in stays a manual step,
because it stores the password (Microsoft's
[Autologon](https://learn.microsoft.com/sysinternals/downloads/autologon) does it safely).

On macOS, [`packages/runner/setup.sh`](../packages/runner/setup.sh) does the same. Install Roblox Studio in
`/Applications` and sign in with the CI account. Then sign in to the Mac's desktop as the user
the runner will run as, and run this from Terminal there (no sudo; it refuses to run as root):

```bash
bash packages/runner/setup.sh --url https://github.com/you/your-game   # asks for the token
```

It checks that Studio is installed, installs Rokit if it is missing, downloads the runner to
`~/actions-runner` (which must be yours, mode 700 and with no access control entries; it stops if
an existing folder is not, or if another account could swap it through a folder above it) and
registers it with the label `studio`. It adds a LaunchAgent
(`com.playthrough.runner`) that starts the runner in your desktop session at every login, under
`caffeinate` so the Mac stays awake while it runs; a launch daemon would run outside the desktop,
where Studio cannot open. It changes no power or lock settings: it prints the `pmset` commands
and Lock Screen settings to change yourself. `--dry-run`, `--labels`, `--runner-folder` and
`--task-name` work as on Windows. Automatic login (System Settings > Users & Groups, with
FileVault off) stays a manual step. Watch the first job: if macOS asks to allow Roblox Studio
anything, allow it, since nobody will be there to answer later.

Then make `playthrough doctor --runner` the first step of the e2e job: it fails the job early,
with the reason, when the runner has no desktop session or a tool is missing.

## Setting up a runner machine

1. **A dedicated Windows or macOS machine or VM**, with a desktop session. Studio draws windows,
   so it cannot run as a background service with no desktop.
2. **Install Roblox Studio and sign in** with an account that can open your game's place files.
   Use a dedicated account for CI, not a person's own.
3. **Install the [GitHub Actions runner](https://docs.github.com/en/actions/hosting-your-own-runners/managing-self-hosted-runners/adding-self-hosted-runners)**
   and give it a label, for example `studio`.
4. **Run the runner in the signed-in user's session, not as a service.** On Windows, start
   `run.cmd` from that user's login (a Startup shortcut or a scheduled task "at log on"), and turn
   on automatic sign-in so the session comes back after a reboot. A runner installed as a
   Windows service runs in session 0, where Studio has no desktop and hangs.
5. **Install [Rokit](https://github.com/rojo-rbx/rokit)** for that user, so jobs can
   `rokit install` the project's tools.
6. **Leave the machine alone.** Turn off sleep and the screen saver's lock. Nobody should use its
   mouse while jobs run: tests move the real pointer.

## A workflow

```yaml
# .github/workflows/e2e.yml
name: e2e

on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  e2e:
    runs-on: [self-hosted, studio]
    timeout-minutes: 30
    concurrency: studio-${{ runner.name }} # one Studio suite per machine at a time
    steps:
      - uses: actions/checkout@v4
      - name: Tools
        run: rokit install
      - name: Packages
        run: wally install
      - name: Runner check
        uses: BlockoutGames/playthrough@v0
        with:
          args: doctor --runner
      - name: End-to-end tests
        uses: BlockoutGames/playthrough@v0
        with:
          args: run --workers 2 --coverage --junit playthrough.xml --json playthrough.json
      - name: Results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: playthrough-results
          path: |
            playthrough.xml
            playthrough.json
            .playthrough/
            !.playthrough/work/
```

The JUnit file works with any test-report action that reads JUnit, if you want results shown on
the pull request.

## Several machines

With more than one runner, give each a part of the spec files with `--shard i/n`. Each shard
takes every nth file, so a folder's files spread over the machines. A shard with no files
passes.

```yaml
jobs:
  e2e:
    runs-on: [self-hosted, studio]
    strategy:
      fail-fast: false
      matrix:
        shard: [1, 2, 3]
    steps:
      # checkout, tools and packages as above
      - uses: BlockoutGames/playthrough@v0
        with:
          args: run --shard ${{ matrix.shard }}/3 --retries 1 --junit playthrough-${{ matrix.shard }}.xml
```

Each shard writes its own reports. To see them as one, upload each shard's report and merge them
in a last job ([Merging reports](report.md#shards-merging-reports)). The coverage of every shard
adds up there too:

```yaml
      # last step of each shard
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: report-${{ matrix.shard }}
          path: |
            .playthrough/
            !.playthrough/work/

  report:
    needs: e2e
    if: always()
    runs-on: ubuntu-latest
    steps:
      - uses: actions/download-artifact@v4
        with:
          pattern: report-*
          path: shards
      - uses: BlockoutGames/playthrough@v0
        with:
          args: merge-reports shards --report merged
      - uses: actions/upload-artifact@v4
        with:
          name: playthrough-report
          path: merged/
```

To use Codecov or Coveralls instead, upload each shard's `.playthrough/coverage/lcov.info`. They merge the
uploads of one commit.

## Keep forks off your runner

**Never run pull requests from forks on a self-hosted runner.** A pull request's specs are code,
and they would run on your machine with your Studio account. GitHub's own advice is to use
self-hosted runners only with private repositories, or with workflows forks cannot trigger. The
workflow above runs only on pushes to `main` and by hand, never on `pull_request`.

For a private repository whose contributors you trust, you can add `pull_request:` too. For a
public one, run the suite on `main` after merging, or have a maintainer start it by hand for a
pull request they have read.

## How long a run takes

Studio's start dominates: about 15 to 20 seconds per spec file, then the tests themselves. With
`--workers`, spec files run in parallel, so a suite of eight files takes about as long as two or
three on four workers. Each worker needs 1 to 2 GB of memory for Studio and its players.
