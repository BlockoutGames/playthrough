--!strict
local Playthrough = require("../../../../packages/runtime/src")
local Expect = require("../../../../packages/runtime/src/Shared/Assertions/Expect")
local test, expect = Playthrough.test, Playthrough.expect

-- The message a failing expectation throws, or nil when it passes.
local function failure(run: () -> ()): string?
	local ok, problem: any = pcall(run)
	if ok then
		return nil
	end
	assert(Expect.isFailure(problem), `not a Playthrough failure: {problem}`)
	return (problem :: any).message
end

return Playthrough.spec(function()
	test("value matchers pass and fail with readable messages", function()
		expect(failure(function()
			expect(1).toBe(1)
		end)).toBeNil()
		expect(failure(function()
			expect(1).toBe(2)
		end)).toBe("expected 1 to be 2")
		expect(failure(function()
			expect({ a = 1 }).toEqual({ a = 2 })
		end)).toBe("not equal: .a: got 1, expected 2")
		expect(failure(function()
			expect("abc").toHaveLength(2)
		end)).toBe("expected length 2, got 3")
	end)

	test("never inverts a matcher", function()
		expect(1).never.toBe(2)
		expect(failure(function()
			expect(nil).never.toBeNil()
		end)).toBe("expected a value, got nil")
	end)

	test("matchers accept a colon call too", function()
		local expectation = expect(3) :: any
		expectation:toBe(3)
		expect(failure(function()
			expectation:toBe(4)
		end)).toBe("expected 3 to be 4")
	end)

	test("comparisons, closeness, contain and match", function()
		expect(5).toBeGreaterThan(4)
		expect(5).toBeGreaterThanOrEqual(5)
		expect(4).toBeLessThan(5)
		expect(4).toBeLessThanOrEqual(4)
		expect(0.1 + 0.2).toBeCloseTo(0.3, 5)
		expect({ "a", "b" }).toContain("b")
		expect("hello world").toContain("o w")
		expect("Coins: 12").toMatch("%d+")
		expect(false).toBeFalsy()
		expect(0).toBeTruthy()
	end)

	test("toThrow matches a part of the message", function()
		expect(function()
			error("boom: out of coins")
		end).toThrow("out of coins")
		expect(failure(function()
			expect(function() end).toThrow()
		end)).toBe("expected the function to throw")
		-- With no pattern, a function that throws passes, and fails under never.
		expect(function()
			error("boom")
		end).toThrow()
		expect(failure(function()
			expect(function()
				error("boom")
			end).never.toThrow()
		end)).toContain("expected the function not to throw")
	end)

	test("expect.poll retries until the read passes", function()
		local reads = 0
		expect
			.poll(function()
				reads += 1
				return reads
			end, { timeout = 1, interval = 0 })
			.toBe(3)
		expect(reads).toBe(3)
	end)

	test("expect.poll fails after its timeout", function()
		local message = failure(function()
			expect
				.poll(function()
					return 1
				end, { timeout = 0.05, interval = 0.01 })
				.toBe(2)
		end)
		expect(message).toBe("expected 1 to be 2 (polled for 0.05s)")
	end)
end)
