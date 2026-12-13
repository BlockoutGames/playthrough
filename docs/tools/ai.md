# AI agents

Playthrough suits coding agents (Claude Code, Codex, Gemini CLI, Copilot, Cursor): an agent can
change the game, run the real game with real players from a terminal, and read why a test
failed, including what was on each player's screen, without anyone opening Studio.

## The skill

[`packages/skill/SKILL.md`](../../packages/skill/SKILL.md) is a skill in the [Agent Skills](https://agentskills.io) format:
how to run Playthrough, write end-to-end and unit specs, read a failure and close coverage gaps.
An agent loads it when a task needs it.

`playthrough init` installs it into each skill folder the project already has:

| Folder                         | Read by                                    |
| ------------------------------ | ------------------------------------------ |
| `.agents/skills/playthrough/`  | Codex, Gemini CLI, GitHub Copilot, Cursor  |
| `.claude/skills/playthrough/`  | Claude Code                                |

With neither folder, copy the file into your agent's skills folder yourself. A copy that
exists is left alone, so a new version of the skill reaches a project when you delete the old
copy and run `init` again.

## MCP server

`playthrough mcp` serves Playthrough's tools over the [Model Context Protocol](https://modelcontextprotocol.io)
(stdio). An agent calls a tool and gets a few lines back: counts, each failure with its message
and `file:line`, and paths to the full log or report to read only when it needs them. It never
gets a whole run's output.

**Claude Code**, from the project folder:

```bash
claude mcp add playthrough -- playthrough mcp
```

**Cursor**: `.cursor/mcp.json` in the project:

```json
{ "mcpServers": { "playthrough": { "command": "playthrough", "args": ["mcp"] } } }
```

**VS Code** (Copilot agent mode): `.vscode/mcp.json` in the project:

```json
{ "servers": { "playthrough": { "type": "stdio", "command": "playthrough", "args": ["mcp"] } } }
```

The server runs in the folder the client starts it in, which must be the project's (the folder
with `playthrough.toml` or `default.project.json`). It speaks the current protocol (2026-07-28,
per-request `_meta`) and the earlier ones that start with `initialize` (2025-11-25 back to
2024-11-05).

| Tool                    | Returns                                                                       |
| ----------------------- | ----------------------------------------------------------------------------- |
| `list_tests`            | Tests per level, then one line per test: `level file:line name`. Nothing runs. |
| `run_tests`             | Runs `playthrough test` (level, files, grep, test, lastFailed, coverage, headed): passed, failed, flaky, skipped, files that did not run, up to 10 failures (file, line, test, first line of the error), the exit code and the paths of the log, the JSON results and the report. |
| `rerun_failed`          | `run_tests` with `--last-failed`.                                              |
| `last_results`          | The last run of each level, summarised as `run_tests` does, without running.  |
| `get_failure`           | One failure in full: the error, the spec lines around it, the player's screen, the game's errors, steps, earlier attempts, the trace page. |
| `flaky_tests`           | Tests whose status changed over the runs in the report's history.             |
| `coverage_gaps`         | Coverage totals, then the files missing most: functions never called and line ranges never run. |
| `inspect_module`        | A module's exported functions with their types and lines, and which are tested ([`playthrough inspect`](../reference/cli.md#playthrough-inspect)). |
| `generate_tests`        | Writes tests for a module's untested functions ([`playthrough generate`](../reference/cli.md#playthrough-generate)): the spec's path and the tests' names, not their code. |
| `get_config`            | The resolved `playthrough.toml`, and which keys the file or environment set.  |
| `doctor`                | Ready or not, and each problem.                                               |
| `survey_game`           | What the game has ([`playthrough survey`](../reference/cli.md#playthrough-survey)), in a few lines; reuses the last survey unless `refresh`. |
| `generate_survey_specs` | Writes the specs from the survey (`dryRun` to see the list), never over an edited file. |
| `e2e_targets`           | The survey's elements as e2e spec code: a locator per button and text box (hidden ones marked), the call per remote, prompt and click target; `withTests` adds a whole test each. |
| `read_log`              | Lines of a file in the project: those matching `grep`, or the last `tail`, at most 100. |

A `run_tests` answer, for a run with one failure, is about 600 bytes:

```json
{"didNotRun":0,"exitCode":1,"failed":1,"failures":[{"error":"client 1: expect(getByTestId(\"open-shop\")).toBeAccessible(): after 5s, got 1 issue:","file":"e2e/generated/interface/Interface.e2e.luau","line":64,"test":"the Shop button (ShopButton) is accessible and takes a click"}],"flaky":0,"log":".playthrough/mcp/run_tests.log","passed":4,"report":".playthrough/index.html","results":".playthrough/mcp/run_tests.json","seconds":71.4,"skipped":0}
```

No tool runs a shell command or reads or writes outside the project: test filters and paths are
checked, and the only programs started are `playthrough` itself (to run the project's specs or
the survey) and, through it, Studio. A run starts Studio as `playthrough test` does: out of sight
on Windows, one run at a time.

### A game with no tests yet

`survey_game`, then `generate_survey_specs`, then `run_tests`: smoke, remote, DataStore, join,
interface, prompt, click detector and tool specs from what the game has, each saying what passing means. Edit them
freely; regenerating leaves edited files alone ([Specs from the survey](../reference/cli.md#specs-from-the-survey)).

## What helps an agent

- **Failures are text.** Each failure has the spec line, the steps, the game's errors and every
  player's screen as an outline of elements with their text, role and test id, so an agent
  can see what a player saw.
- **`--json <file>`** writes every result, with the same details, for an agent that would rather
  parse than read.
- **Exit codes** say what kind of problem it is: `1` a test failed, `2` the run could not start
  (`playthrough doctor` says why).
- **`--grep` and file filters** rerun one test in seconds instead of the whole suite.
- **`--coverage`** names the lines no test runs, a list an agent can work through.

## In your instructions

Add a line to the project's `AGENTS.md` or `CLAUDE.md` so agents test their work:

```markdown
Before saying a change is done, run `playthrough test`, then `playthrough run` for the specs
the change touches (`playthrough run <name>`). A change a player can see gets an e2e spec.
```

On Windows a run keeps Studio out of sight ([Studio in the background](../reference/cli.md#studio-in-the-background)),
so an agent can run tests on the machine you are using. On macOS a run opens Studio windows that
real input disturbs, so give an agent a machine (or a [self-hosted runner](ci.md)) where that is
fine. Either way, one run at a time.
