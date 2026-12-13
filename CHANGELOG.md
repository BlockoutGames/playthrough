# Changelog

Every notable change to Playthrough. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - Unreleased

The first release.

### Added

- Unit specs in Lune, integration specs on one Studio server with no players, and end-to-end specs
  with real players, clicks and a real server, under one `spec`, `describe`, `test` and `expect`
  API, laid out in `tests/unit`, `tests/integration` and `tests/e2e` ([Test levels](docs/levels.md)).
- Sessions, locators, actions and auto-waiting assertions for end-to-end tests
  ([Writing tests](docs/writing-tests.md), [API reference](docs/api.md)).
- Tests generated from a module's code with `playthrough inspect` and `playthrough generate`
  ([Generating tests](docs/generating-tests.md)).
- The `playthrough` command: `run`, `test`, `init`, `doctor`, `serve`, `show-report`, `list` and
  more, with their options and exit codes ([Command line](docs/cli.md)).
- `playthrough.toml` in sections, every setting also from a `PLAYTHROUGH_*` variable
  ([Configuration](docs/configuration.md)).
- Recipes for games built on Charm, Promise, ProfileStore and Fusion ([Packages](docs/packages.md)).
- The Studio plugin: a test explorer in the open Studio, a locator picker and a recorder
  ([Studio plugin](docs/plugin.md)).
- The VS Code extension: specs in the Testing view, failures at their line and coverage in the
  editor ([VS Code extension](docs/vscode.md)).
- Existing Jest-Lua and TestEZ suites run unchanged under `playthrough test`
  ([Jest-Lua](docs/jest.md), [TestEZ](docs/testez.md)).
- Line, function and branch coverage in Lune and in Studio, with lcov, Cobertura and minimums
  ([Coverage](docs/coverage.md)).
- One HTML report per run with each test's error, screen, trace and logs, the coverage, and the
  history of recent runs ([HTML report](docs/report.md)).
- A GitHub Action, failure annotations, a job summary, a coverage comment on pull requests, and a
  runner kit for self-hosted Studio runners ([Continuous integration](docs/ci.md)).
- Git hooks that run the unit specs you changed before each commit or push ([Git hooks](docs/git.md)).
- An agent skill and an MCP server for coding agents ([AI agents](docs/ai.md)).

[Unreleased]: https://github.com/BlockoutGames/playthrough/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/BlockoutGames/playthrough/releases/tag/v0.1.0
