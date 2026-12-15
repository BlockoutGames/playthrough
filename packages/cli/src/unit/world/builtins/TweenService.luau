--!strict
-- TweenService in a world (TweenInfo is in unit/engine.luau). Keeps: Create (a Tween instance
-- for an instance and its goals, each goal checked to be a property), Play (the goals are set once
-- DelayTime + Time pass under world:advance, then PlaybackState is Completed and Completed fires),
-- Pause (Play resumes with the time left), Cancel (Completed fires with Cancelled; Play starts
-- over). Does not claim the values in between, easing, RepeatCount, Reverses, GetValue or
-- SmoothDamp.

local roblox: any = require("@lune/roblox")
local Engine = require("../engine")
local datatypes = require("../../engine")

type State = { instance: any, info: any, goals: { [string]: any }, left: number, timer: thread?, started: number }

return function(engine: Engine.Engine)
	local membrane = engine.membrane
	local scheduler = engine.scheduler
	local states: { [any]: State } = setmetatable({}, { __mode = "k" }) :: any
	local PlaybackState = roblox.Enum.PlaybackState

	local function stateOf(tween: any): State
		return states[membrane.real(tween)]
	end

	local function stop(tween: any, state: State, playback: any)
		if state.timer then
			scheduler.task.cancel(state.timer)
			state.timer = nil
		end
		membrane.write(tween, "PlaybackState", playback, true)
	end

	engine.builtin("TweenService", {
		Create = function(_, instance: any, info: any, goals: { [string]: any }): any
			assert(membrane.real(instance), "TweenService:Create: the first argument must be an Instance")
			assert(
				datatypes.typeof(info) == "TweenInfo",
				"TweenService:Create: the second argument must be a TweenInfo"
			)
			for property in goals do
				local _ = instance[property] -- errors for a member the instance does not have
			end
			local tween = membrane.wrap(roblox.Instance.new("Tween"))
			membrane.write(tween, "Instance", instance, true)
			membrane.write(tween, "PlaybackState", PlaybackState.Begin, true)
			states[membrane.real(tween)] = {
				instance = instance,
				info = info,
				goals = table.clone(goals),
				left = info.DelayTime + info.Time,
				started = 0,
			}
			return tween
		end,
	})
	engine.builtin("Tween", {
		Play = function(tween: any)
			local state = stateOf(tween)
			if state.timer then
				return
			end
			if datatypes.real(tween.PlaybackState) ~= PlaybackState.Paused then
				state.left = state.info.DelayTime + state.info.Time
			end
			state.started = scheduler.now()
			membrane.write(tween, "PlaybackState", PlaybackState.Playing, true)
			state.timer = scheduler.task.delay(state.left, function()
				state.timer = nil
				for property, value in state.goals do
					membrane.write(state.instance, property, value, false)
				end
				membrane.write(tween, "PlaybackState", PlaybackState.Completed, true)
				membrane.fire(tween, "Completed", PlaybackState.Completed)
			end)
		end,
		Pause = function(tween: any)
			local state = stateOf(tween)
			if state.timer then
				state.left -= scheduler.now() - state.started
				stop(tween, state, PlaybackState.Paused)
			end
		end,
		Cancel = function(tween: any)
			local state = stateOf(tween)
			local playing = state.timer ~= nil or datatypes.real(tween.PlaybackState) == PlaybackState.Paused
			stop(tween, state, PlaybackState.Cancelled)
			if playing then
				membrane.fire(tween, "Completed", PlaybackState.Cancelled)
			end
		end,
	})
end
