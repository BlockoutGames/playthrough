# tests

Unit specs, run in Lune by `lune run test` with Playthrough's own `spec`, `test` and `expect`.
`tests/runtime/` covers the runtime's pure modules and `tests/cli/` the command's logic; the
folders mirror `src/`. A spec file is `<Module>.spec.luau` and returns `Playthrough.spec(body)`.

What needs Roblox (input, locators, sessions) is tested end to end by the self-test in
`fixtures/demo/` instead.
