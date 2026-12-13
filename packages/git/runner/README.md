# <img src="../../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/git/runner

Playthrough's end-to-end specs drive real Roblox Studio, so CI needs a machine of your own where
Studio is installed, signed in and able to open windows. This kit turns a Windows or macOS
machine into that runner, for GitHub Actions or GitLab CI, in one command.

- [`setup.ps1`](setup.ps1): Windows. Run it in PowerShell opened with **Run as administrator**,
  signed in as the user the runner will run as.
- [`setup.sh`](setup.sh): macOS. Run it from Terminal in that user's desktop session, without
  sudo.
- [`update.ps1`](update.ps1), [`update.sh`](update.sh): update the runner to the latest release.
- [`remove.ps1`](remove.ps1), [`remove.sh`](remove.sh): unregister the runner and remove what
  setup added.
- [`hooks/`](hooks): the job hooks setup installs, which close a Studio a crashed job left open.

CI files to copy, one per service:

| Folder | Service |
| ------ | ------- |
| [`github/playthrough.yml`](github/playthrough.yml) | GitHub Actions: copy to `.github/workflows/`. |
| [`gitlab/playthrough.gitlab-ci.yml`](gitlab/playthrough.gitlab-ci.yml) | GitLab CI: `include:` it. |
| [`azure/azure-pipelines.yml`](azure/azure-pipelines.yml) | Azure Pipelines. |
| [`bitbucket/bitbucket-pipelines.yml`](bitbucket/bitbucket-pipelines.yml) | Bitbucket Pipelines. |
| [`forgejo/playthrough.yml`](forgejo/playthrough.yml) | Forgejo Actions and Gitea Actions. |

Each runs unit specs on the service's hosted machines and end-to-end specs on your Studio
machine. The scripts set up GitHub and GitLab runners only; for Azure, Bitbucket, Forgejo and
Gitea, install the service's own agent the same way: in the user's desktop session, never as a
service. See [docs/tools/ci.md](../../../docs/tools/ci.md#other-services).

## Setup

Each setup script checks that Studio is installed, installs Rokit if it is missing, downloads the
runner (GitHub's runner, or GitLab Runner), registers it, copies the job hooks into its folder,
and starts it in the signed-in user's session at every logon: a scheduled task on Windows, a
LaunchAgent under `caffeinate` on macOS. Never as a Windows service or a launch daemon, where
Studio has no desktop and cannot open.

```powershell
.\setup.ps1 -Url https://github.com/you/your-game                # GitHub, Windows
.\setup.ps1 -Provider gitlab -Url https://gitlab.com             # GitLab, Windows
```

```bash
bash setup.sh --url https://github.com/you/your-game            # GitHub, macOS
bash setup.sh --provider gitlab --url https://gitlab.com         # GitLab, macOS
```

Each asks for the token without echoing it. For GitHub it is a registration token (the
repository's Settings > Actions > Runners > New self-hosted runner). For GitLab, first create the
runner in GitLab (Settings > CI/CD > Runners > New project runner), give it the tag `studio`
there, and use its authentication token, which starts with `glrt-`.

| Windows         | macOS             | Default                                           | Meaning |
| --------------- | ----------------- | ------------------------------------------------- | ------- |
| `-Provider`     | `--provider`      | `github`                                          | `github` or `gitlab`. |
| `-Url`          | `--url`           | required                                          | GitHub: the repository or organization. GitLab: the instance, such as `https://gitlab.com`. |
| `-Token`        | `--token`         | asked for                                         | Better left out, so it stays out of the history. On macOS, `PLAYTHROUGH_RUNNER_TOKEN` works too. |
| `-Labels`       | `--labels`        | `studio`                                          | GitHub only. A GitLab runner's tags are set in GitLab. |
| `-RunnerFolder` | `--runner-folder` | `C:\actions-runner` or `C:\gitlab-runner`; `~/actions-runner` or `~/gitlab-runner` | Where the runner goes. |
| `-TaskName`     | `--task-name`     | `Playthrough runner`; `com.playthrough.runner`    | The scheduled task, or the LaunchAgent's label. |
| `-DryRun`       | `--dry-run`       |                                                   | Print every step without changing anything. |

Running setup again is safe: it keeps an existing registration and copies the job hooks again.

## Update

```powershell
.\update.ps1 -Provider gitlab
```

```bash
bash update.sh --provider gitlab
```

For GitLab Runner, it downloads the latest release into the runner folder, checks it against
GitLab's SHA-256 list, and if it is newer, stops the runner (a running job ends), replaces it and
starts it again. GitHub's runner updates itself, so for GitHub it says so and stops; `-Force`
(`--force`) downloads it again anyway, keeping its registration. It refuses a runner folder other
accounts could have changed, as setup does.

| Windows         | macOS             | Default                           | Meaning |
| --------------- | ----------------- | --------------------------------- | ------- |
| `-Provider`     | `--provider`      | `github`                          | `github` or `gitlab`. |
| `-RunnerFolder` | `--runner-folder` | as setup                          | The runner's folder. |
| `-TaskName`     | `--task-name`     | as setup                          | The scheduled task, or the LaunchAgent's label. |
| `-Force`        | `--force`         |                                   | GitHub only: download the runner again. |
| `-DryRun`       | `--dry-run`       |                                   | Print every step without changing anything. |

## Remove

```powershell
.\remove.ps1                     # GitHub; asks for a removal token
.\remove.ps1 -Provider gitlab -Force
```

```bash
bash remove.sh
bash remove.sh --provider gitlab --force
```

It stops the runner (a running job ends), unregisters it, and removes the scheduled task or
LaunchAgent. GitHub needs a removal token, from the repository's Settings > Actions > Runners >
the runner > Remove; it is asked for without echoing. GitLab needs none: `gitlab-runner
unregister` uses the runner's own token. If unregistering fails, the script says so and goes on:
remove the runner in GitHub's or GitLab's settings then.

The folder stays unless you pass `-Force` (`--force`), and even then only if it holds a runner:
`.runner` and `run.cmd` (`run.sh`) for GitHub, `config.toml` and `gitlab-runner` for GitLab. Any
other folder is refused, so a mistyped path never deletes anything. Sleep, the screen saver and
automatic sign-in stay as they were.

| Windows         | macOS             | Default                           | Meaning |
| --------------- | ----------------- | --------------------------------- | ------- |
| `-Provider`     | `--provider`      | `github`                          | `github` or `gitlab`. |
| `-Token`        | `--token`         | asked for                         | GitHub only: the removal token. On macOS, `PLAYTHROUGH_RUNNER_TOKEN` works too. |
| `-RunnerFolder` | `--runner-folder` | as setup                          | The runner's folder. |
| `-TaskName`     | `--task-name`     | as setup                          | The scheduled task, or the LaunchAgent's label. |
| `-Force`        | `--force`         |                                   | Also delete the runner folder. |
| `-DryRun`       | `--dry-run`       |                                   | Print every step without changing anything. |

## Job hooks

A job that crashes or is cancelled can leave Studio open, still using the machine's memory and
screen. Setup copies `hooks/job-started` and `hooks/job-completed` (`.ps1` on Windows,
`.sh` on macOS) into the runner folder's `hooks/` and has the runner run them around every job:
GitHub's runner through its `.env` file (`ACTIONS_RUNNER_HOOK_JOB_STARTED` and
`ACTIONS_RUNNER_HOOK_JOB_COMPLETED`), GitLab Runner through `pre_build_script` and
`post_build_script` in its `config.toml`.

Each hook:

- closes every Studio whose command line opens a place in a `.playthrough/work` folder under this
  runner's folder, which is how Playthrough starts Studio. A Studio you opened yourself, or one
  another runner started, is never touched;
- deletes `.playthrough/work` folders in the job's workspace that nothing has touched for a day;
- prints nothing when there is nothing to do, and never fails the job.

GitLab skips `post_build_script` when a job fails, so there `job-started` does the cleanup before
the next job. On Windows, GitHub's runner runs a `.ps1` hook without bypassing the execution
policy, so setup checks it first: under `Restricted` or `AllSigned` it leaves the hooks out and
says how to allow them (`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`). A runner that was
already running reads new hooks only once restarted.

## Security

The runner folder holds what the scheduled task or LaunchAgent starts, the job hooks, and GitLab's
`config.toml` with the runner's token, so only the runner's user can change it. On Windows the
script creates it open only to that user, SYSTEM and Administrators, and refuses an existing
folder that is a link, inherits access, grants anyone else access, or has another owner. On macOS
the folder must be the user's (or root's), mode 700, not a symbolic link and with no access
control entries, and no folder above it may let another account swap it. The scripts never
repair a folder: they stop and say why. `update` refuses such a folder too, and `remove` will not
run its programs (it tells you to unregister the runner in the service's settings instead).

Tokens go to the runner through the environment, never on a command line. GitLab Runner's
download is checked against GitLab's published SHA-256 list; the other downloads are not
checksum-verified.

Automatic sign-in after a reboot, and on macOS the power and lock settings, stay manual steps.
See [docs/tools/ci.md](../../../docs/tools/ci.md) for those, the workflows and GitLab jobs, and keeping forks off
the runner.
