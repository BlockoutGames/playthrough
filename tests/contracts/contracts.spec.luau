--!strict
-- The stand-ins' contracts on a unit-spec world. The contracts themselves are in
-- fixtures/demo/tests/shared/contracts, where the demo's integration specs run the same checks
-- on the real engine in Studio (fixtures/demo/tests/integration/contracts), all but Players, which
-- needs an engine that adds players. The worlds come from the CLI's source, so the run measures
-- the stand-ins these checks reach.
local Mock = require("../../packages/runtime/src/Shared/Doubles/Mock")
local Playthrough = require("../../packages/runtime/src")
local world = require("../../packages/cli/src/unit/world")

return Playthrough.spec(function()
	local function engine()
		local w = world.new({ runtime = "packages/runtime/src" }, nil, Mock)
		return {
			game = w.game,
			Instance = w.Instance,
			dataStores = w:dataStores(),
			advance = function(seconds: number)
				w:advance(seconds)
			end,
			join = function(userId: number?): any
				return w:join(userId)
			end,
			leave = function(player: any)
				w:leave(player)
			end,
			spawn = function(player: any): any
				return w:spawn(player)
			end,
		}
	end
	for _, contract in
		{
			require("../../fixtures/demo/tests/shared/contracts/Instance"),
			require("../../fixtures/demo/tests/shared/contracts/Services"),
			require("../../fixtures/demo/tests/shared/contracts/Players"),
			require("../../fixtures/demo/tests/shared/contracts/Saves"),
		} :: { any }
	do
		contract(Playthrough.test, Playthrough.expect, engine)
	end
end)
