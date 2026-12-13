# AI agents

Playthrough suits coding agents (Claude Code, Codex, Gemini CLI, Copilot, Cursor): an agent can
change the game, run the real game with real players from a terminal, and read why a test
failed, including what was on each player's screen, without anyone opening Studio.

## The skill

`skills/playthrough/SKILL.md` is a skill in the [Agent Skills](https://agentskills.io) format:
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

On Windows a run keeps Studio out of sight ([Studio in the background](cli.md#studio-in-the-background)),
so an agent can run tests on the machine you are using. On macOS a run opens Studio windows that
real input disturbs, so give an agent a machine (or a [self-hosted runner](ci.md)) where that is
fine. Either way, one run at a time.
