# Playthrough for VS Code

**Run your Roblox game's tests from VS Code's Testing view, and see every failure and every
uncovered line right in the editor.**

![A spec file with a failed test marked at its line, beside the Testing view's tree of files and tests](images/hero.png)

[Playthrough](https://github.com/BlockoutGames/playthrough) tests Roblox games: unit specs run
in Lune in a fraction of a second, and end-to-end specs play your game in Roblox Studio with real
players, real clicks and a real server. This extension runs the `playthrough` command for you and
shows what it finds.

## Features

### Every spec and test in the Testing view

![The Testing view listing spec files, describe blocks and tests with pass and fail icons](images/test-explorer.png)

Spec files are listed under **Unit**, **Integration** and **End-to-end**, each with its
`describe` blocks and tests. Run everything, one file, one block or one test from the tree or from the ▶ in the
editor's gutter. The list refreshes when you save a spec or `playthrough.toml`.

### Failures at the line that failed

![A failed expectation shown inline, with its message open in a peek below the line](images/failure-peek.png)

A failed test is marked at its failing line with its message. Click the message to open it in a
peek, and step through the failures from there. The full output of each run is in the **Test
Results** panel.

### Coverage in the editor

![The Test Coverage view with per-file percentages beside a source file with covered and uncovered lines highlighted](images/coverage.png)

Choose **Run with Coverage** to see which lines, functions and branches ran. Covered and missed
lines are highlighted in the gutter, and the **Test Coverage** view lists each file's coverage
and functions.

### Commands for the common jobs

![The command palette filtered to the Playthrough commands](images/commands.png)

Run the file you're in, the test under the cursor, or only the tests that failed last time. Open
the HTML report, set up a project, check your setup, or start `playthrough serve` for the Studio
plugin. The status bar shows whether `serve` is running; click it to start or stop it.

### `playthrough.toml` completion and checking

![Completion in playthrough.toml suggesting a setting with its description](images/toml-schema.png)

With the [Even Better TOML](https://marketplace.visualstudio.com/items?itemName=tamasfe.even-better-toml)
extension installed, every setting in `playthrough.toml` is completed and described, and an
unknown key or a bad value is marked.

### Snippets

Type `spec`, `unitspec`, `test`, `describe`, `beforeEach`, `expect` or `click` in a `.luau` file
and press Tab.

## Getting started

1. Install the `playthrough` command with [Rokit](https://github.com/rojo-rbx/rokit):

   ```bash
   rokit add BlockoutGames/playthrough
   ```

2. Open a project folder with a `playthrough.toml`. If it doesn't have one, run
   **Playthrough: Set Up Project (init)**.
3. Open the **Testing** view (the flask in the Activity Bar) and press **Run Tests**.

## Commands

| Command                                  | What it does                                                   |
| ---------------------------------------- | -------------------------------------------------------------- |
| **Playthrough: Run Current File**        | Runs the spec file open in the editor.                         |
| **Playthrough: Run Test at Cursor**      | Runs the test or `describe` block nearest above the cursor.    |
| **Playthrough: Rerun Failed Tests**      | Runs only the tests that failed last time.                     |
| **Playthrough: Show Report**             | Opens the HTML report of the last runs in your browser.        |
| **Playthrough: Set Up Project (init)**   | Runs `playthrough init` to add `playthrough.toml` and an example spec. |
| **Playthrough: Check Setup (doctor)**    | Runs `playthrough doctor` to check everything a run needs.     |
| **Playthrough: Start Serve**             | Starts `playthrough serve` for the Studio plugin.              |
| **Playthrough: Stop Serve**              | Stops it.                                                      |
| **Playthrough: Toggle Serve**            | Starts or stops it (the status bar item runs this).            |

## Settings

| Setting               | Default         | Description                                                    |
| --------------------- | --------------- | -------------------------------------------------------------- |
| `playthrough.command` | `"playthrough"` | The command that runs the CLI. Words are split on spaces; quote a word that contains one. |
| `playthrough.env`     | `{}`            | Environment variables for every Playthrough command, such as `{ "PLAYTHROUGH_STUDIO": "C:/path/to/RobloxStudioBeta.exe" }`. |

## Requirements

- The `playthrough` command, version 0.1.0 or later.
- A folder with a `playthrough.toml`. The extension starts only in such a workspace.
- A trusted workspace, since running specs runs the project's code.
- Roblox Studio, for integration and end-to-end specs. Unit specs need only the command.

## Troubleshooting

**"Could not find playthrough"**: the command isn't on your `PATH`. Run `rokit install` in the
project, or set `playthrough.command` to the full path of the executable. A bare name is looked
up on `PATH` only, never in the project folder.

**"Playthrough could not list the tests"**: the error is shown on that item in the Testing view.
Run **Playthrough: Check Setup (doctor)** to find what's missing.

**Integration or end-to-end tests fail before they start**: Playthrough could not start Roblox
Studio. Install it and sign in, or point `PLAYTHROUGH_STUDIO` at it in `playthrough.env`.

**A spec file is missing from the tree**: a file is listed when its level's `specs` setting in
`playthrough.toml` takes it in, or when its name ends in `.unit.luau`, `.integration.luau` or
`.e2e.luau`. Run `playthrough list` in a terminal to see what Playthrough finds.

## Learn more

- [The VS Code extension](https://github.com/BlockoutGames/playthrough/blob/HEAD/docs/vscode.md)
- [Getting started with Playthrough](https://github.com/BlockoutGames/playthrough/blob/HEAD/docs/getting-started.md)
- [Writing tests](https://github.com/BlockoutGames/playthrough/blob/HEAD/docs/writing-tests.md)
- [Coverage](https://github.com/BlockoutGames/playthrough/blob/HEAD/docs/coverage.md)
- [Configuration](https://github.com/BlockoutGames/playthrough/blob/HEAD/docs/configuration.md)

## License

MIT
