--# selene: allow(undefined_variable)
-- TestEZ's ways to skip: a skipped test would fail if it ran.
return function()
	it("runs the rest", function()
		expect(true).to.equal(true)
	end)

	itSKIP("skips with itSKIP", function()
		error("should not run")
	end)

	itFIXME("skips with itFIXME", function()
		error("should not run")
	end)

	describeSKIP("describeSKIP", function()
		it("skips everything inside", function()
			error("should not run")
		end)
	end)

	describe("SKIP()", function()
		SKIP()

		it("skips its describe", function()
			error("should not run")
		end)
	end)
end
