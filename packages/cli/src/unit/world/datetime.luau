--!strict
-- Roblox's DateTime for a world, on the world's clock: DateTime.now() moves with world:advance.
-- Keeps now, fromUnixTimestamp(Millis), fromIsoDate, fromUniversalTime, UnixTimestamp(Millis),
-- ToIsoDate, ToUniversalTime and ToLocalTime (on Lune's @lune/datetime). Does not claim
-- FormatUniversalTime or FormatLocalTime (Roblox's own tokens and locales): those error.

local LuneDateTime = require("@lune/datetime")

local datetime = {}

local function fields(time: any): { [string]: number }
	return {
		Year = time.year,
		Month = time.month,
		Day = time.day,
		Hour = time.hour,
		Minute = time.minute,
		Second = time.second,
		Millisecond = time.millisecond,
	}
end

local function unsupported(name: string): () -> ()
	return function()
		error(`DateTime:{name} has no stand-in in unit specs: test this at the integration level`, 2)
	end
end

-- The DateTime global for a world whose Unix time in seconds is `now()`.
function datetime.new(now: () -> number): any
	local DateTime = {}

	local function make(millis: number): any
		local inner = LuneDateTime.fromUnixTimestamp(millis / 1000)
		return table.freeze({
			UnixTimestamp = millis // 1000,
			UnixTimestampMillis = millis,
			ToIsoDate = function(): string
				local t = inner:toUniversalTime()
				local stamp =
					string.format("%04d-%02d-%02dT%02d:%02d:%02d", t.year, t.month, t.day, t.hour, t.minute, t.second)
				return if t.millisecond > 0 then `{stamp}.{string.format("%03d", t.millisecond)}Z` else `{stamp}Z`
			end,
			ToUniversalTime = function()
				return fields(inner:toUniversalTime())
			end,
			ToLocalTime = function()
				return fields(inner:toLocalTime())
			end,
			FormatUniversalTime = unsupported("FormatUniversalTime"),
			FormatLocalTime = unsupported("FormatLocalTime"),
		})
	end

	function DateTime.now(): any
		return make(math.floor(now() * 1000))
	end
	function DateTime.fromUnixTimestamp(seconds: number): any
		return make(math.floor(seconds * 1000))
	end
	function DateTime.fromUnixTimestampMillis(millis: number): any
		return make(math.floor(millis))
	end
	function DateTime.fromIsoDate(text: string): any?
		local ok, parsed = pcall(LuneDateTime.fromIsoDate, text)
		return if ok then make(parsed.unixTimestampMillis) else nil
	end
	function DateTime.fromUniversalTime(
		year: number?,
		month: number?,
		day: number?,
		hour: number?,
		minute: number?,
		second: number?,
		millisecond: number?
	): any
		local made = LuneDateTime.fromUniversalTime({
			year = year or 1970,
			month = month or 1,
			day = day or 1,
			hour = hour or 0,
			minute = minute or 0,
			second = second or 0,
			millisecond = millisecond or 0,
		})
		return make(made.unixTimestampMillis)
	end
	return table.freeze(DateTime)
end

return datetime
