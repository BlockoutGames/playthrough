--!strict
-- The stand-ins' contracts on a unit-spec world. The contracts themselves are in
-- fixtures/demo/tests/shared/contracts, where the demo's integration specs run the same checks
-- on the real engine in Studio (fixtures/demo/tests/integration/contracts), all but Players, which
-- needs an engine that adds players.
local Playthrough = require("../../packages/runtime/src")

return Playthrough.spec(function()
	local function engine()
		local world = Playthrough.world()
		return {
			game = world.game,
			Instance = world.Instance,
			dataStores = world:dataStores(),
			advance = function(seconds: number)
				world:advance(seconds)
			end,
			join = function(userId: number?): any
				return world:join(userId)
			end,
			leave = function(player: any)
				world:leave(player)
			end,
			spawn = function(player: any): any
				return world:spawn(player)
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
