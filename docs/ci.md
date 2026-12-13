# Continuous integration

Playthrough runs real Roblox Studio, so a CI job needs a machine where Studio is installed,
signed in, and able to open windows. GitHub's hosted runners have no signed-in Studio, so the
end-to-end suite runs on a **self-hosted runner**: a Windows or macOS machine you control.
Everything else (lint, types, unit tests) can stay on GitHub's hosted runners.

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
      - name: End-to-end tests
        run: playthrough run --workers 2 --junit playthrough.xml --json playthrough.json
        env:
          FORCE_COLOR: "1"
      - name: Results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: playthrough-results
          path: |
            playthrough.xml
            playthrough.json
```

The JUnit file works with any test-report action that reads JUnit, if you want results shown on
the pull request.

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
