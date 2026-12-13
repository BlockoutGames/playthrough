--!strict
-- The panel's text: durations, counts, each file's summary line, each test's mark and the
-- coverage heading. Pure, so it is tested in Lune.

local Results = require("./Results")
local Types = require("./Types")

local Format = {}

local MARKS: { [string]: string } =
	{ passed = "✓", failed = "✗", skipped = "–", pending = "○", running = "…" }
local STATE_TONES: { [string]: Types.Tone } = { passed = "good", failed = "bad", flaky = "flaky" }

function Format.seconds(value: number?): string
	local s = value or 0
	return if s < 1 then `{math.floor(s * 1000 + 0.5)}ms` else string.format("%.1fs", s)
end

-- "1 test", "2 tests".
function Format.plural(count: number, noun: string): string
	return `{count} {noun}{if count == 1 then "" else "s"}`
end

-- A test row's mark for a state ("running" and "pending" included).
function Format.mark(state: string): (string, Types.Tone)
	-- A flaky test has no mark of its own: it shows the pending one, in the flaky colour.
	return MARKS[state] or MARKS.pending, STATE_TONES[state] or "muted"
end

-- A spec file's line under its name after a run.
function Format.summary(result: Types.Result): (string, Types.Tone)
	if result.error then
		return `did not run: {result.error}`, "bad"
	end
	local counts = Results.counts(result)
	local parts = {}
	for _, state in { "passed", "flaky", "failed", "skipped" } do
		if counts[state] > 0 then
			table.insert(parts, `{counts[state]} {state}`)
		end
	end
	return `{table.concat(parts, " · ")} in {Format.seconds(result.seconds)}`,
		if counts.failed > 0 then "bad" else "good"
end

-- A spec file's line under its name before it runs.
function Format.listing(listing: Types.Listing): (string, Types.Tone)
	if listing.error then
		return listing.error, "bad"
	end
	return Format.plural(#listing.tests, "test"), "muted"
end

-- The status line when a run ends without an error.
function Format.runEnded(failed: number): (string, Types.Tone)
	if failed > 0 then
		return `{failed} failed. The report and the terminal running playthrough serve have the details.`, "bad"
	end
	return "All passed.", "good"
end

function Format.coverageTone(percent: number): Types.Tone
	return if percent >= 90 then "good" elseif percent >= 60 then "flaky" else "bad"
end

function Format.coverageHeading(coverage: Types.Coverage): string
	if #coverage.files == 0 then
		return "No coverage yet. Run playthrough run --coverage (or test --coverage) in the terminal, then refresh."
	end
	local when = if coverage.at then os.date("%Y-%m-%d %H:%M", coverage.at) else "the last run"
	return `{string.format("%.1f", coverage.percent or 0)}% of lines, from the {coverage.kind or ""} run of {when}. Click a script to open it at its first missed line.`
end

return Format
