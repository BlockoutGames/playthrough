--!strict
-- The shapes `playthrough serve` and a run hand the plugin. A module of types only, with no Roblox
-- use, so the pure modules and their Lune specs can share them.

export type Spec = { file: string, path: { string } }
export type Changes = { version: number, files: { string } }

export type Test = {
	name: string,
	status: string, -- "passed" | "failed" | "skipped"
	flaky: boolean?,
	seconds: number?,
	line: number?,
	error: any?,
	logs: { { message: any } }?,
}
-- The table a spec file's run ends with; `error` is set when the file did not run at all.
export type Result = { file: string, tests: { Test }, seconds: number?, error: string? }
-- A spec file's tests as its body declares them, without running them.
export type Listing = { tests: { { name: string, line: number? } }, error: string? }

export type CoverageFile = {
	file: string,
	instance: { string }?,
	percent: number,
	covered: number,
	total: number,
	missed: { number },
}
export type Coverage = { kind: string?, at: number?, percent: number?, files: { CoverageFile } }

-- How a line of text reads: the theme colours each.
export type Tone = "text" | "muted" | "good" | "bad" | "flaky"

return {}
