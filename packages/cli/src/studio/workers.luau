--!strict
-- Studio workers, for the levels that run in Studio: each worker owns a copy of the test place
-- (Studio locks a place file while it has it open) and takes jobs off one shared queue until it
-- is empty. A job is one run of Studio on the worker's place: an end-to-end file, or an
-- integration session of many files. Both levels go through here, so a change to how a worker
-- holds Studio (keeping one open between jobs) reaches both.

local fs = require("@lune/fs")
local task = require("@lune/task")
local paths = require("../util/paths")
local place = require("./place")

local workers = {}

-- Runs `job` for every item of `queue`, `count` at a time, and returns when all are done. A job
-- may put items back at the queue's front (files a crashed session never reached). Before each
-- job, `stop` may end the run: it returns the line to print, and the items left are dropped.
function workers.run<T>(
	count: number,
	placeFile: string,
	queue: { T },
	job: (item: T, placeFile: string, worker: number) -> (),
	stop: ((queue: { T }) -> string?)?
)
	local remaining = count
	for worker = 1, count do
		local copy = paths.join(place.WORK, `worker-{worker}.rbxl`)
		fs.writeFile(copy, fs.readFile(placeFile))
		task.spawn(function()
			while #queue > 0 do
				local reason = if stop then stop(queue) else nil
				if reason then
					print(reason)
					table.clear(queue)
					break
				end
				job(table.remove(queue, 1) :: T, copy, worker)
			end
			remaining -= 1
		end)
	end
	while remaining > 0 do
		task.wait(0.2)
	end
end

return workers
