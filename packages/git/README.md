# <img src="../../docs/assets/icon-128.png" width="32" align="top" alt=""> packages/git

Playthrough's git and CI tooling: everything that runs around `playthrough`, not inside it.

| Folder | What it holds |
| ------ | ------------- |
| [`runner/`](runner/README.md) | The runner kit: `setup`, `update` and `remove` scripts that turn a Windows or macOS machine into a self-hosted GitHub Actions or GitLab CI runner with Roblox Studio, and the job hooks they install. |
| [`runner/github/`](runner/github/playthrough.yml) | A GitHub Actions workflow to copy: unit specs on hosted runners, end-to-end specs on the Studio runner. |
| [`runner/gitlab/`](runner/gitlab/playthrough.gitlab-ci.yml) | The same as GitLab CI jobs, to `include:`. |
| [`runner/azure/`](runner/azure/azure-pipelines.yml) | The same for Azure Pipelines. |
| [`runner/bitbucket/`](runner/bitbucket/bitbucket-pipelines.yml) | The same for Bitbucket Pipelines. |
| [`runner/forgejo/`](runner/forgejo/playthrough.yml) | The same for Forgejo Actions and Gitea Actions. |
| [`hooks/`](hooks) | Git hooks: `pre-commit` runs the unit specs that changed, `pre-push` runs them all. |

The GitHub Action is [`action.yml`](../../action.yml) at the repository's root, not here: GitHub
finds an action only at the root of its repository, and `uses: BlockoutGames/playthrough@v0`
points there. The pre-commit framework's [`.pre-commit-hooks.yaml`](../../.pre-commit-hooks.yaml)
is at the root for the same reason.

See [docs/tools/ci.md](../../docs/tools/ci.md) for CI and [docs/tools/git.md](../../docs/tools/git.md) for the git hooks.
