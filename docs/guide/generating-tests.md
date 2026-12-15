# Generating tests

Playthrough writes the boilerplate of a unit spec from the module it tests, the way IntelliJ
does for JUnit. It reads the module's source (nothing runs), finds the functions it exports and
their types, finds which of them specs already test, and writes a test for each one that has
none: the real call, arguments built from the types, edge cases, and checks that run. You then
replace each TODO with the exact value you expect.

```sh
playthrough inspect src/shared/Prices.luau     # what it exports, and what is tested
playthrough generate src/shared/Prices.luau    # write tests for what is not
playthrough test --unit tests/unit/shared/Prices.spec.luau
```

The same module, specs and settings always give the same file.

## What `inspect` reads

```text
$ playthrough inspect packages/runtime/src/Shared/Protocol.luau
packages/runtime/src/Shared/Protocol.luau (Protocol)
  Protocol.mark(name: string)  line 31, untested
  Protocol.encodeCoverage(coverage: Coverage): EncodedCoverage  line 119, 1 test
  Protocol.mergeCoverage(into: Coverage, encoded: EncodedCoverage)  line 132, 1 test
  Protocol.isRobloxMessage(message: string): boolean  line 145, untested
types: Ready, Log, Reply, Command, LogEntry, StepTiming, TestStatus, TraceEntry, TestResult, FileResult, Hits, Coverage, EncodedCoverage
specs: tests/cli/coverage/coverage.spec.luau, tests/cli/report/retries.spec.luau, tests/runtime/Shared/Trace.spec.luau
```

The exports are the functions of the table the module returns (`return M`, `return { ... }`, or
either in `table.freeze(...)`):

| Written as                                     | Read as                                     |
| ---------------------------------------------- | ------------------------------------------- |
| `function M.add(a: number, b: number?): number` | a function, `b` optional, returns `number` |
| `M.add = function(a: number) ... end`          | a function                                  |
| `M.add = add` (a local function)               | a function                                  |
| `return { add = add, sub = function() end }`   | two functions                               |
| `function M:buy(name: string)`                 | a method                                    |
| `function M.label(self: M, text: string)`      | a method (its first parameter is `self`)    |
| `function M.new(...)`                          | the constructor; methods are called on what it returns |

A parameter is optional when its type ends in `?` or includes `nil`, or it is `...`. Names that
start with `_` are private and left out. `export type` and `type` declarations are listed with
their text, and the generator uses them to build arguments: a parameter of type `Range` gets
`{ low = 1, high = 1 }` when the module declares `type Range = { low: number, high: number }`.

**Which members are tested** is a heuristic, since nothing runs: a spec file whose `require`
names the module (`require("../src/Prices")` or `require(script.Parent.Prices)`) tests a
member in each `test` or `it` that calls `Alias.member(` or `Alias:member(` (Alias being the
local the require is assigned to), calls `:member(` on anything when the member is a method, or
has the member's name as a whole word in its title or in the title of a `describe` around it.

`--json` prints all of it, with each member's parameters, return type, line and the tests
(file, line, name) that cover it.

## What `generate` writes

The spec goes in the level's folder at the module's path, without `src` folders and a leading
`packages` folder: `src/shared/Prices.luau` gets `tests/unit/shared/Prices.spec.luau`
(`--level integration`: `tests/integration/...`). When the level's `specs` is a glob, or that
folder is inside another level's, the file gets the level's suffix instead
(`Prices.unit.luau`), which puts it in that level wherever it is.

For each untested function there is one test named after what it does, and one per edge case
of each parameter:

```luau
test("isRobloxMessage returns a boolean for a string", function()
	local result = Protocol.isRobloxMessage("text")
	-- TODO: expect(result).toEqual(<the exact value>)
	expect(typeof(result)).toBe("boolean")
end)

test("isRobloxMessage handles an empty string for message", function()
	local result = Protocol.isRobloxMessage("")
	-- TODO: expect the exact outcome; if an empty string should be refused, expect an error
	expect(typeof(result)).toBe("boolean")
end)
```

| Parameter type         | Argument                  | Edge cases                                       |
| ---------------------- | ------------------------- | ------------------------------------------------ |
| `number`               | `1`                       | `0`, `-1`, `math.huge`, `0 / 0` (NaN)            |
| `string`               | `"text"`                  | `""`, `string.rep("a", 10000)`                   |
| `boolean`              | `true`                    | `false`                                          |
| `{ T }`, `{ [K]: V }`  | `{ <a T> }`, `{}`         | `{}`                                             |
| a record or its alias  | its required fields       |                                                  |
| `Vector3`, `Vector2`, `CFrame`, `Color3`, `UDim`, `UDim2` | a value | the zero or identity value          |
| `Instance`             | `Instance.new("Folder")`  |                                                  |
| a literal or a union   | its first member          |                                                  |
| a function type        | a function that returns a value of its result type |                         |
| optional (`T?`)        | as `T`                    | and `nil`                                        |
| anything else          | `{} :: any`, with a TODO  |                                                  |

What a test checks follows the return type: `typeof(result)` for a type whose `typeof` is
known, `result == nil or typeof(result) == ...` for an optional one, `toBeDefined()` for any
other value, and `never.toThrow()` for a function that returns nothing. A method gets an
instance from the module's `new`, with arguments built the same way.

Generated tests pass `lune run check`'s formatting (StyLua), lint (Selene) and strict types. A
test can still fail: one that calls a function needing setup (a `begin` before a `match`), an
engine service Lune does not have, or a real object where the TODO asks for one. That failure
is the point: it shows what the TODO must say.

## An existing spec

If the spec is already there, `generate` adds only tests for members no spec tests, and only
names the file does not have. They go before the spec function's closing `end)`; the file's
require of the module is used, and one is added after `local Playthrough = require(...)` if
there is none. Nothing the file has is changed or removed. A file it cannot add to safely (a
TestEZ or Jest-Lua spec, or one without `local test, expect` from Playthrough) is left alone
with a message saying why. Run it again and it adds nothing.

## Options

| Option                | Does                                                                   |
| --------------------- | ---------------------------------------------------------------------- |
| `--level unit`        | The unit folder (the default); `integration` for the integration one.  |
| `--member <name>`     | Only that function's tests.                                            |
| `--dry-run`           | Print the file it would write; write nothing.                          |
| `--json`              | Print `{ file, exists, written, alias, specs, tests: [{ name, member, kind, code, snippet }], text, problem }`. `text` is the whole file; `snippet` is the test as a VS Code snippet, each argument a tab stop. |

## In VS Code

The [extension](../tools/vscode.md#generating-tests) does the same from the editor: **Go to Test or Create Test**
goes between a module and its specs and offers to create one, a CodeLens over each function
shows its tests or generates them, and typing `test` in a spec offers a whole test for each
function of the module it requires that has none.

## End-to-end specs

Unit tests come from a module's code; end-to-end tests come from the game itself.
[`playthrough survey`](../reference/cli.md#playthrough-survey) plays it once and saves what it has: remotes,
ProximityPrompts, ClickDetectors, Tools, and the buttons and text boxes a player sees on join.
From that:

- `playthrough survey --write` writes whole specs into `generated/` folders: remotes against bad
  arguments, a clean join, the interface, each prompt triggered after a walk, each ClickDetector's
  part clicked (the server's `MouseClick` must fire for that player), and each Tool equipped (the
  character holds it on the server and on the player's screen). A file you edit is never
  written over ([Specs from the survey](../reference/cli.md#specs-from-the-survey)).
- In VS Code, end-to-end specs complete with the game's elements: after `player:` a locator for
  each button and text box (`getByTestId("open-shop")`, or by text or name where there is no test
  id), `fireServer` or `invokeServer` for each remote, `triggerPrompt(...)` and `clickPart(...)`;
  inside `getByTestId("` the game's test ids, inside `fireServer("` its remotes; and typing `test`
  offers whole tests ([Completing end-to-end specs](../tools/vscode.md#completing-end-to-end-specs)).
- `playthrough survey --cached --targets --json -` prints the same as JSON, and the MCP tool
  `e2e_targets` hands it to agents ([AI agents](../tools/ai.md#mcp-server)).
- The Studio plugin's recorder writes a spec from what you do in a play session, and **Save as
  spec** puts it in your e2e folder through `playthrough serve` ([Recorder](../tools/plugin.md#recorder)).

```text
$ playthrough survey --cached --targets --json - | jq '.locators[0], .tests[0].code'
{ "code": "getByTestId(\"open-shop\")", "role": "button", "label": "Shop", "gui": "DemoGui", ... }
"test(\"clicking Shop opens what it should\", function(session)\n\tlocal player = session:client(1)\n..."
```

Every locator, remote and test comes from the last survey: survey again after the game changes.

## Limits

- A module that returns a function, a metatable call or a value built at run time has no
  members to read.
- Generic types (`<T>`) and `typeof(...)` are not followed; their arguments get a TODO.
- The editor follows requires by path from a spec back to its module, not
  `require(script.Parent.X)`.
