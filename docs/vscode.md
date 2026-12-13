# VS Code extension

The **Playthrough** extension for VS Code lists your spec files and tests in the **Testing**
view, runs them with the `playthrough` command, and shows each failure at its line and the
coverage in the editor. It runs the same commands you run in a terminal, so a run from VS Code
and a run from the command line give the same results.

## Installing

Install **Playthrough** from the VS Code Marketplace, or build it from a clone of this
repository:

```bash
cd packages/vscode
npm install
npx @vscode/vsce package
code --install-extension playthrough-0.1.0.vsix
```

The extension needs the `playthrough` command (`rokit add BlockoutGames/playthrough`). It starts
when the workspace has a `playthrough.toml`, and only in a trusted workspace, because running
specs runs the project's code.

## The test explorer

End-to-end specs are under **End-to-end** and unit specs under **Unit**. Each file lists its
`describe` blocks and tests, as `playthrough list` finds them. A spec that fails to load shows
its error on the file. The list updates when you save a spec file or `playthrough.toml`.

| To                     | Do                                                                    |
| ---------------------- | --------------------------------------------------------------------- |
| Run a file, block or test | Press **▶** beside it, or in the gutter of the spec.               |
| Measure coverage       | Choose **Run with coverage**. The editor shows the lines that ran.   |
| Run the test you are in | **Playthrough: Run Test at Cursor** runs the nearest test above the cursor. |
| Rerun what failed      | **Playthrough: Rerun Failed Tests** (`--last-failed`).               |
| See the whole run      | **Playthrough: Show Report** opens the [HTML report](report.md).     |

Unit specs run with `playthrough test` and end-to-end specs with `playthrough run`. One test runs
with `--test` and its full name, so the rest of its file is skipped. The command's output is in
the **Test Results** panel. A failed test shows its message at the failing line. Cancelling a
run stops the command and every Studio it started.

## Coverage

**Run with coverage** adds `--coverage`, then reads `lcov.info` from the coverage folder
(`.playthrough/coverage/`, or `[coverage] folder`). VS Code shows each line that ran or did not, each function's calls, and each
branch. A run of both unit and end-to-end specs adds their coverage up.

## Serve

**Playthrough: Start Serve** runs `playthrough serve` in its own terminal, for the
[Studio plugin](plugin.md). The status bar shows whether it is running; click it to start or
stop it.

## `playthrough.toml`

With the [Even Better TOML](https://marketplace.visualstudio.com/items?itemName=tamasfe.even-better-toml)
extension, `playthrough.toml` gets completion, a description of each key and a check of its
value. An unknown key is marked, as `playthrough` would refuse it.

## Snippets

In a `.luau` file, type a prefix and press Tab:

| Prefix       | Inserts                                          |
| ------------ | ------------------------------------------------ |
| `spec`       | An end-to-end spec file with one test.           |
| `unitspec`   | A unit spec file with one test.                  |
| `test`       | `test("…", function(session) … end)`             |
| `describe`   | `describe("…", function() … end)`                |
| `beforeEach` | `test.beforeEach(function(session) … end)`       |
| `expect`     | `expect(…).toBe(…)`, with a choice of matcher.   |
| `click`      | `session:client(1):getByRole("button", { name = "…" }):click()` |

## Settings

| Setting               | Default         | Meaning                                                              |
| --------------------- | --------------- | -------------------------------------------------------------------- |
| `playthrough.command` | `"playthrough"` | The command that runs the CLI. To run it from source: `lune run packages/cli/src/main.luau --`. |
| `playthrough.env`     | `{}`            | Environment variables for every command, such as `PLAYTHROUGH_STUDIO`. |
| `playthrough.headed`  | `false`         | Show Studio's windows during integration and end-to-end runs (`--headed`); off, they run out of sight on Windows. |

A bare command name is looked up on `PATH` only, never in the project folder, so a file in a
project you open cannot stand in for `playthrough`.

## Limits

- One project per window. In a multi-root workspace, the first folder with a `playthrough.toml`
  is used.
- A `describe` block has no line of its own in `playthrough list`, so it sits at its first
  test's line. **Run Test at Cursor** on a block's `describe` line runs the test above it.
