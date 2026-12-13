# tests

Unit specs, run in Lune by `lune run test` (the CLI's own `playthrough test`, from source) with
Playthrough's own `spec`, `describe`, `test` and `expect`.
`tests/runtime/` covers the runtime's pure modules and `tests/cli/` the command's logic; 
folders mirror each package's `src/` (`tests/cli/coverage/` for `packages/cli/src/coverage/`). A spec file is `<Module>.spec.luau` and returns `Playthrough.spec(body)`.

What needs Roblox (input, locators, sessions) is tested end to end by the self-test in
`fixtures/demo/` instead.
