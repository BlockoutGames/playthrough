--# selene: allow(undefined_variable)
-- TestEZ's ways to focus: once anything is focused, the rest is skipped, and would fail if it ran.
return function()
	itFOCUS("runs a focused it", function()
		expect(true).to.equal(true)
	end)

	describeFOCUS("describeFOCUS", function()
		it("runs everything inside", function()
			expect(true).to.equal(true)
		end)
	end)

	describe("FOCUS()", function()
		FOCUS()

		it("focuses its describe", function()
			expect(true).to.equal(true)
		end)
	end)

	it("skips an unfocused it", function()
		error("should not run")
	end)
end
