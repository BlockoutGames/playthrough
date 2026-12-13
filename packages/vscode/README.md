<p align="center"><img src="images/icon.png" width="96" alt="Playthrough"></p>

# Playthrough for VS Code

Run [Playthrough](https://github.com/BlockoutGames/playthrough) tests from VS Code. Playthrough
tests Roblox games end to end: real players, real clicks and a real server in Roblox Studio. It
also runs unit specs in Lune.

This extension puts every spec file and test in VS Code's **Testing** view, runs them with the
`playthrough` command, and shows each result, failure and coverage in the editor.

## Features

- **Test explorer.** End-to-end specs (`*.e2e.luau`) and unit specs (`*.spec.luau`) are listed
  by file, `describe` block and test. The list updates when you save a spec or
  `playthrough.toml`.
- **Run a file, a block or one test.** A failed test shows its error at the failing line.
- **Coverage.** **Run with coverage** passes `--coverage` and shows the lines, functions and
  branches that ran, from `lcov.info`.
- **Commands** to run the current file, run the test at the cursor, rerun the failed tests, open
  the HTML report, and start or stop `playthrough serve` for the Studio plugin.
- **`playthrough.toml` checking.** With the
  [Even Better TOML](https://marketplace.visualstudio.com/items?itemName=tamasfe.even-better-toml)
  extension, each key is completed, described and checked.
- **Snippets** for spec files, `test`, `describe`, `beforeEach`, `expect` and a click.

## Requirements

- The `playthrough` command, installed with [Rokit](https://github.com/rojo-rbx/rokit):
  `rokit add BlockoutGames/playthrough`.
- A project with `playthrough.toml` (`playthrough init` writes one).
- Roblox Studio, for end-to-end specs. Unit specs need only the command.

The extension starts when the workspace has a `playthrough.toml`. It needs a trusted workspace,
because running specs runs the project's code.

## Settings

| Setting               | Default         | Meaning                                                              |
| --------------------- | --------------- | -------------------------------------------------------------------- |
| `playthrough.command` | `"playthrough"` | The command that runs the CLI. Words are split on spaces; quote a word that holds one. To run the CLI from source: `lune run packages/cli/src/main.luau --`. |
| `playthrough.env`     | `{}`            | Environment variables for every command, such as `PLAYTHROUGH_STUDIO`. |

A bare command name is looked up on `PATH` only, never in the project folder.

## Commands

| Command                              | Does                                                          |
| ------------------------------------ | ------------------------------------------------------------- |
| **Playthrough: Run Current File**    | Runs the spec file open in the editor.                        |
| **Playthrough: Run Test at Cursor**  | Runs the test or block nearest above the cursor.              |
| **Playthrough: Rerun Failed Tests**  | Runs the tests that failed last time (`--last-failed`).       |
| **Playthrough: Show Report**         | Opens the HTML report of the last runs (`playthrough show-report`). |
| **Playthrough: Set Up Project (init)** | Runs `playthrough init` in a terminal.                      |
| **Playthrough: Check Setup (doctor)** | Runs `playthrough doctor` in a terminal.                     |
| **Playthrough: Start Serve**         | Starts `playthrough serve` for the Studio plugin, in its own terminal. |
| **Playthrough: Stop Serve**          | Stops it.                                                     |

The status bar shows whether `serve` is running. Click it to start or stop it.

## How a run works

Each run calls the CLI in the project folder: `playthrough test` for unit specs and
`playthrough run` for end-to-end specs, with the chosen files, `--test "<full name>"` for one
test, and `--json` to read the results. Its output is in the **Test Results** panel. Cancelling
a run stops the command and the Studio sessions it started.

## License

MIT
