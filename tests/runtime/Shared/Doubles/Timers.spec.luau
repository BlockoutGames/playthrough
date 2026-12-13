--!strict
local Playthrough = require("../../../../packages/runtime/src")
local Runner = require("../../../../packages/runtime/src/Shared/Spec/Runner")
local Spec = require("../../../../packages/runtime/src/Shared/Spec/Spec")
local Timers = require("../../../../packages/runtime/src/Shared/Doubles/Timers")
local realTask = require("@lune/task")
local test, expect, timers = Playthrough.test, Playthrough.expect, Playthrough.timers

-- What a module under test sees as `task` and `os`.
local fakeTask: any, fakeOs: any = Timers.task, Timers.os

return Playthrough.spec(function()
	test.afterEach(function()
		timers.useReal()
	end)

	test("delayed calls run when the clock reaches them, in order", function()
		timers.useFake()
		local calls = {}
		fakeTask.delay(2, function(name: string)
			table.insert(calls, name)
		end, "two")
		fakeTask.delay(1, function()
			table.insert(calls, "one")
		end)
		fakeTask.defer(function()
			table.insert(calls, "deferred")
		end)
		expect(timers.pending()).toBe(3)
		timers.advance(0)
		expect(calls).toEqual({ "deferred" })
		timers.advance(1.5)
		expect(calls).toEqual({ "deferred", "one" })
		timers.advance(0.5)
		expect(calls).toEqual({ "deferred", "one", "two" })
		expect(timers.pending()).toBe(0)
	end)

	test("task.wait resumes its thread with the time it waited, and os.clock follows", function()
		timers.useFake()
		local started = fakeOs.clock()
		local waited: number? = nil
		realTask.spawn(function()
			waited = fakeTask.wait(3)
		end)
		timers.advance(2)
		expect(waited).toBeNil()
		timers.advance(1)
		expect(waited).toBeCloseTo(3, 6)
		expect(fakeOs.clock() - started).toBeCloseTo(3, 6)
	end)

	test("runAll runs what timers schedule; runOnlyPending only what was pending", function()
		timers.useFake()
		local count = 0
		local function again()
			count += 1
			if count < 3 then
				fakeTask.delay(1, again)
			end
		end
		fakeTask.delay(1, again)
		timers.runOnlyPending()
		expect(count).toBe(1)
		timers.runAll()
		expect(count).toBe(3)
	end)

	test("a timer that schedules itself forever stops runAll", function()
		timers.useFake()
		local function forever()
			fakeTask.defer(forever)
		end
		fakeTask.defer(forever)
		expect(function()
			timers.runAll()
		end).toThrow("does a timer schedule itself forever?")
	end)

	test("cancel drops a pending timer, and a timer's error reaches advance", function()
		timers.useFake()
		local ran = false
		local thread = fakeTask.delay(1, function()
			ran = true
		end)
		fakeTask.cancel(thread)
		fakeTask.delay(2, function()
			error("timer broke")
		end)
		expect(function()
			timers.advance(2)
		end).toThrow("timer broke")
		expect(ran).toBe(false)
	end)

	test("os.time follows the fake clock from the time it is set to", function()
		timers.useFake()
		timers.setSystemTime(1000)
		timers.advance(61)
		expect(fakeOs.time()).toBe(1061)
		-- Steps that don't add up exactly in floating point still give whole seconds.
		for _ = 1, 10 do
			timers.advance(0.1)
		end
		expect(fakeOs.time()).toBe(1062)
	end)

	test("real timers pass through, and the module's own task is the fake one", function()
		expect(Timers.isFake()).toBe(false)
		expect(fakeOs.clock()).toBeCloseTo(os.clock(), 1)
		-- This spec's `task` is the one `playthrough test` gives every module outside the runtime.
		expect(task).toBe(fakeTask)
		timers.useFake()
		local fired = false
		task.delay(10, function()
			fired = true
		end)
		timers.advance(10)
		expect(fired).toBe(true)
	end)

	test("the runner puts real time back after each test", function()
		local results = Runner.run(
			Spec.collect(Spec.define(function()
				Spec.test("fakes", function()
					timers.useFake()
				end)
			end)),
			{
				scheduler = {
					spawn = realTask.spawn :: any,
					cancel = realTask.cancel,
					step = function()
						realTask.wait()
					end,
					clock = os.clock,
				},
			}
		)
		expect(results[1].status).toBe("passed")
		expect(Timers.isFake()).toBe(false)
	end)
end)
