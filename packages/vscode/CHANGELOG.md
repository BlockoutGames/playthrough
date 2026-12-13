# Changelog

## 0.1.0

The first release.

- The Testing view lists end-to-end and unit specs by file, `describe` block and test, from
  `playthrough list`, and updates when a spec or `playthrough.toml` is saved.
- Run a file, a block or one test, with or without coverage. Failures show at their line;
  coverage shows lines, functions and branches.
- Commands to run the current file, run the test at the cursor, rerun failed tests, show the
  report, run `init` and `doctor`, and start or stop `serve`, with a status bar item for `serve`.
- A schema for `playthrough.toml`, for the Even Better TOML extension.
- Luau snippets for specs, tests, blocks, hooks, assertions and clicks.
