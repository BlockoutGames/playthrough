# API reference

Everything a spec can use. For how to use it well, read [Writing tests](../../guide/writing-tests.md).

```luau
local Playthrough = require("../../DevPackages/Playthrough") -- from a spec in tests/e2e/
local test, expect, describe = Playthrough.test, Playthrough.expect, Playthrough.describe
```

| Page | What is in it |
| ---- | ------------- |
| [Specs and tests](spec.md) | Declaring a spec and its tests: options, `test`, `describe`, fixtures, fake timers and property-based tests. |
| [Sessions and players](players.md) | The session a test gets, its players, walking and prompts in the world, and network conditions. |
| [Remotes and saves](remotes.md) | Remote events a test can read and fire, exploit testing, and the in-memory DataStores. |
| [Locators](locators.md) | Finding what a player sees, acting on it, and the states an element can be in. |
| [Assertions](expect.md) | `expect` and its matchers, retried locator checks, snapshots, accessibility, perf budgets and leak checks. |
