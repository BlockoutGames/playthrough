# TestEZ

`playthrough test` runs specs written for [TestEZ](https://github.com/Roblox/testez) unchanged,
in Lune, with no Studio. A project keeps its TestEZ suite as it is and adds end-to-end specs
beside it, with one runner and one report for both.

## Setting it up

Point `unit` at the folder that holds the specs. TestEZ projects usually keep each
`Module.spec.lua` beside its module:

```toml
# playthrough.toml
project = "default.project.json"

[unit]
specs = "src"
```

```bash
playthrough test
playthrough test --coverage
```

Spec files are `*.spec.lua` and `*.spec.luau`. Rojo (or Argon, with `builder = "argon"`) must be
installed: `playthrough test` asks it for the project's sourcemap. The bootstrap script that
calls `TestEZ.TestBootstrap:run(...)` is not needed; `playthrough test` finds the specs itself.

## What a spec can use

A TestEZ spec returns a function. `describe`, `it`, `expect` and the hooks are globals inside it:

```lua
local Inventory = require(script.Parent.Inventory)

return function()
	local inventory

	beforeEach(function(context)
		inventory = Inventory.new(2)
		context.owner = "Builderman"
	end)

	describe("add", function()
		it("puts an item in", function(context)
			inventory:add("Sword")
			expect(inventory:count()).to.equal(1)
			expect(inventory:find("Shield")).never.to.be.ok()
			expect(context.owner).to.equal("Builderman")
		end)

		it("refuses more than its capacity", function()
			inventory:add("Sword")
			inventory:add("Shield")
			expect(function()
				inventory:add("Bow")
			end).to.throw("inventory is full")
		end)
	end)
end
```

- **A describe per file.** The tests of `Inventory.spec.lua` sit in a describe named `Inventory`,
  as in TestEZ: `Inventory › add › puts an item in`.
- **Tests.** `describe` and `it`, with `itFOCUS`, `itSKIP`, `itFIXME`, `describeFOCUS`,
  `describeSKIP`, `fit`, `xit`, `fdescribe` and `xdescribe`, and `FOCUS()`, `SKIP()` and `FIXME()`
  inside a describe. `fail(message)` fails the test and lets it go on.
- **Hooks.** `beforeAll`, `afterAll`, `beforeEach` and `afterEach`. Each test, its hooks and its
  describe's `beforeAll` get TestEZ's context: a table whose keys are written once.
- **Expectations.** `expect(value)` with the `to`, `be`, `been`, `have`, `was` and `at` links,
  `never`, and `equal`, `ok` (not nil), `a`/`an` (by `type`), `near(value, limit?)` and
  `throw(message?)`. A failure reads as TestEZ's does, at the spec's line:
  `Expected value "2" (number), got "1" (number) instead`.
- **Custom matchers.** `expect.extend({ name = function(value, ...) return { pass = ..., message = ... } end })`,
  usually from a `beforeAll`.
- **Requires by instance.** Each file gets a `script`, a `game` and a `workspace` built from the
  sourcemap, as for [Jest-Lua](jest.md#what-a-spec-can-use), with Roblox's datatypes. A require
  of `TestEZ` (by instance or by path) gets Playthrough's adapter; the Wally package is never
  loaded.

## Where it differs from TestEZ

- **Focus is per file.** A focused test skips the rest of its own file, not every file in the run.
- **Matchers from `expect.extend`** last for the rest of the file, not only inside the describe
  whose hook added them, and a name given again replaces the old matcher.
- **An error in a describe body** stops the whole file from loading, instead of failing that
  describe alone.
- **A file's describe** is the file's name alone, not the path of folders above it.
- `HACK_NO_XPCALL` and TestEZ's own modules (`TestBootstrap`, `TestPlanner`, reporters) are not
  there: `playthrough test` reports to the terminal, the HTML report, `--junit` and `--json`.

## Moving to Playthrough's API

Nothing has to move: TestEZ specs and Playthrough specs run side by side, with `--grep`,
`--junit`, `--json` and `--coverage`. To move a file, return `Playthrough.spec(...)` and swap the
matchers:

| TestEZ                                  | Playthrough                                   |
| --------------------------------------- | --------------------------------------------- |
| `return function() ... end`             | `return Playthrough.spec(function() ... end)` |
| `it`, `itFOCUS`, `itSKIP`               | `test`, `test.only`, `test.skip`              |
| `describe`, `describeFOCUS`, `describeSKIP` | `test.describe`, `.only`, `.skip`         |
| `expect(a).to.equal(b)`                 | `expect(a).toBe(b)`                           |
| `expect(a).to.be.ok()`                  | `expect(a).never.toBeNil()`                   |
| `expect(a).to.be.a("number")`           | `expect(typeof(a)).toBe("number")`            |
| `expect(a).to.be.near(b, limit)`        | `expect(a).toBeCloseTo(b, places)`            |
| `expect(fn).to.throw("text")`           | `expect(fn).toThrow("text")`                  |
| `context` in hooks                      | locals in the describe, or `test.extend` fixtures |

See [Writing tests](../guide/writing-tests.md) and the [API reference](../reference/api/index.md).
