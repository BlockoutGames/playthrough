# Test with generated inputs

An example test checks the inputs you thought of. A property test states something that must hold
for every input, then tries a hundred of them, small ones first. When one fails, it shrinks the
input to the smallest that still fails, so the failure is easy to read.

Property tests are plain Luau, so they work in unit specs, where they run in milliseconds.

## 1. Find a property

Most useful properties take one of these shapes:

| Shape            | Example                                                                    |
| ---------------- | -------------------------------------------------------------------------- |
| Round trip       | Saving a profile then loading it gives the same profile.                   |
| Invariant        | A sorted inventory has as many items as before, in order.                  |
| Never breaks     | Any damage amount leaves health between 0 and the maximum.                 |
| Same as a model  | The fast price formula gives what a slow, obvious one does.                |
| Order free       | Adding coins then gems leaves the same wallet as gems then coins.          |

## 2. Write it

`Playthrough.check` takes a list of generators, one per argument, and the function that must not
fail:

```luau
--!strict
local Playthrough = require("../DevPackages/Playthrough")
local test, expect = Playthrough.test, Playthrough.expect
local check, gen = Playthrough.check, Playthrough.gen
local Health = require("../src/shared/Health")

test("damage keeps health in range", function()
	check({ gen.integer(1, 100), gen.integer(-1000, 1000) }, function(max, damage)
		local health = Health.new(max)
		health:damage(damage)
		expect(health.value).toBeGreaterThanOrEqual(0)
		expect(health.value).toBeLessThanOrEqual(max)
	end)
end)
```

`gen.record` builds tables, which suits round trips:

```luau
local profile = gen.record({
	coins = gen.integer(0, 1e6),
	name = gen.string(20),
	items = gen.array(gen.oneOf("sword", "shield", "potion")),
})

test("a profile survives a save", function()
	check({ profile }, function(p)
		expect(Profile.decode(Profile.encode(p))).toEqual(p)
	end)
end)
```

## 3. Read the failure

```text
property failed after 37 cases (repeat it with seed = 81231): smallest failing input: 1, -1
expected 2 to be less than or equal to 1
```

The input is already as small as it gets: a maximum of 1 and a damage of -1, so negative damage
heals past the maximum. Fix the code, then run the same inputs again with the seed:

```luau
check({ gen.integer(1, 100), gen.integer(-1000, 1000) }, fn, { seed = 81231 })
```

Once it passes, drop the seed. Without one, every run draws new inputs, so the property keeps
looking. A failure it finds later prints its own seed.

Keep the case it found as an example test too, so it is checked on every run whatever the seed.

## Tips

- **Keep the property simpler than the code.** A property that repeats the code's own logic
  passes when both are wrong.
- **Bound the generators to real inputs.** If coins can never be negative, generate from 0, and
  test the negative case on its own.
- **More runs for rare cases.** `{ runs = 1000 }` costs little in a unit spec.

## See also

- [Property-based tests](../reference/api/spec.md#property-based-tests): every generator and how it
  shrinks.
