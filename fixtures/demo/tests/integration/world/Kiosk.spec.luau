-- A spec written for TestEZ, unchanged: it returns a function, and describe, it and expect come
-- from TestEZ's globals.
--# selene: allow(undefined_variable) -- TestEZ's globals, given to the function as it runs
return function()
	local kiosk = workspace:WaitForChild("Kiosk")

	describe("the kiosk", function()
		it("has its prompt", function()
			local prompt = kiosk:FindFirstChild("Prompt")
			expect(prompt).to.be.ok()
			expect(prompt.ActionText).to.equal("Open")
			expect(prompt.HoldDuration).to.be.near(0.5)
		end)

		it("stands anchored in the world", function()
			expect(kiosk.Anchored).to.equal(true)
			expect(kiosk:IsDescendantOf(workspace)).to.equal(true)
		end)
	end)
end
