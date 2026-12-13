# <img src="../../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/git/runner

Playthrough's end-to-end specs drive real Roblox Studio, so CI needs a machine of your own where
Studio is installed, signed in and able to open windows. This kit turns a Windows or macOS
machine into that runner, for GitHub Actions or GitLab CI, in one command.

- [`setup.ps1`](setup.ps1): Windows. Run it in PowerShell opened with **Run as administrator**,
  signed in as the user the runner will run as.
- [`setup.sh`](setup.sh): macOS. Run it from Terminal in that user's desktop session, without
  sudo.
- [`gitlab/playthrough.gitlab-ci.yml`](gitlab/playthrough.gitlab-ci.yml): GitLab CI jobs for unit
  and end-to-end specs, to `include:` in a project.

Each script checks that Studio is installed, installs Rokit if it is missing, downloads the
runner (GitHub's runner, or GitLab Runner), registers it, and starts it in the signed-in user's
session at every logon: a scheduled task on Windows, a LaunchAgent under `caffeinate` on macOS.
Never as a Windows service or a launch daemon, where Studio has no desktop and cannot open.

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

**Security.** The runner folder holds what the scheduled task or LaunchAgent starts, and GitLab's
`config.toml` holds the runner's token, so only the runner's user can change it. On Windows the
script creates it open only to that user, SYSTEM and Administrators, and refuses an existing
folder that is a link, inherits access, grants anyone else access, or has another owner. On macOS
the folder must be the user's (or root's), mode 700, not a symbolic link and with no access
control entries, and no folder above it may let another account swap it. The scripts never
repair a folder: they stop and say why. Tokens go to the runner through the environment, never on
a command line. GitLab Runner's download is checked against GitLab's published SHA-256 list;
the other downloads are not checksum-verified.

Automatic sign-in after a reboot, and on macOS the power and lock settings, stay manual steps.
See [docs/ci.md](../../../docs/ci.md) for those, the workflows and GitLab jobs, and keeping forks off
the runner.
