--!strict
-- The stand-ins' contracts on a unit-spec world. The contracts themselves are in
-- fixtures/demo/tests/shared/contracts, where the demo's integration specs run the same checks
-- on the real engine in Studio (fixtures/demo/tests/integration/contracts).
local Playthrough = require("../../packages/runtime/src")

return Playthrough.spec(function()
	local function engine()
		local world = Playthrough.world()
		return {
			game = world.game,
			Instance = world.Instance,
			advance = function(seconds: number)
				world:advance(seconds)
			end,
		}
	end
	for _, contract in
		{
			require("../../fixtures/demo/tests/shared/contracts/Instance"),
		}
	do
		contract(Playthrough.test, Playthrough.expect, engine)
	end
end)
