# Jest-Lua

`playthrough test` runs specs written for [Jest-Lua](https://github.com/jsdotlua/jest-lua)
unchanged, in Lune, with no Studio. A project keeps its unit suite as it is and adds
end-to-end specs beside it, with one runner and one report for both.

## Setting it up

Point `unit` at the folder that holds the specs. Jest-Lua projects usually keep them in
`__tests__` folders beside the code:

```toml
# playthrough.toml
project = "default.project.json"
unit = "src"
```

```bash
playthrough test
playthrough test --coverage
```

Spec files are `*.spec.lua`, `*.spec.luau`, `*.test.lua` and `*.test.luau`. Rojo (or Argon, with
`builder = "argon"`) must be installed: `playthrough test` asks it for the project's sourcemap.

## What a spec can use

A Jest-Lua spec requires `JestGlobals` and the code under test by instance, and returns nothing:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest

local Price = require(script.Parent.Parent.Price)

describe("Price", function()
	it.each({ { 1, 2 }, { 2, 4 } })("doubles %d to %d", function(amount, doubled)
		expect(Price.double(amount)).toBe(doubled)
	end)

	it("formats with a callback", function()
		local symbol, symbolFn = jest.fn()
		symbol.mockReturnValue("$")
		expect(Price.format(5, symbolFn)).toBe("$5")
		expect(symbol).toHaveBeenCalledWith(5)
	end)
end)
```

- **Requires by instance.** Each file gets a `script` and a `game` built from the sourcemap:
  names, `Parent`, children by name, `FindFirstChild`, `WaitForChild`, `GetChildren`,
  `GetService`, `IsA`, `GetFullName`. Requiring an instance loads the file it was built from.
  A require of `JestGlobals` (by instance or by path) gets Playthrough's stand-in; the Wally
  package is never loaded.
- **Globals.** As with Jest-Lua's `injectGlobals`, `describe`, `it`, `test`, `expect`, `jest`,
  the four hooks, `xit`, `xtest`, `fit`, `xdescribe` and `fdescribe` are globals in every spec file.
- **Tests.** `it`/`test` with `.skip`, `.only`, `.todo` and `.each` (`%s`, `%d`, `%i`, `%f`, `%j`,
  `%o`, `%p`, `%#`, `$field`), and `describe` with `.skip`, `.only` and `.each`. The third
  argument of `it` is a timeout in milliseconds. Two tests of one name are numbered: `adds tax (2)`.
- **Matchers.** Jest's value matchers, `.never`, the mock matchers and the asymmetric matchers
  (`expect.any`, `expect.anything`, `expect.objectContaining` and the rest), and `expect.extend`;
  the full list is in the [API reference](api.md#expect).
- **Mocks.** `jest.fn`, `jest.spyOn`, `jest.isMockFunction`, `jest.clearAllMocks`,
  `jest.resetAllMocks` and `jest.restoreAllMocks`.

## What is not there yet

Snapshots (`toMatchSnapshot`), fake timers (`jest.useFakeTimers`), module mocks
(`jest.mock`), `done` callbacks and `expect.assertions`. A spec that uses one fails with its name.
Code under test that calls Roblox APIs beyond the instance tree (`Instance.new`, a service's
methods) needs Studio: test it end to end.

A Playthrough spec (`return Playthrough.spec(...)`) and a Jest-Lua spec can sit side by side;
both report the same way, with `--grep`, `--junit`, `--json` and `--coverage`.
