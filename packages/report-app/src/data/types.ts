// The report's data as page.luau writes it (page.model and the per-file coverage block), after
// load.ts has normalised it: Lune writes an empty list as {}, so every list here is an array once
// loaded. The source of truth is the CLI: packages/cli/src/report/{document,history,attempts,
// environment,source,page}.luau and the runtime's Shared/Protocol.luau.

export type Status = "passed" | "failed" | "skipped";
/** A test's status as the report shows it: flaky is a pass after a retry. */
export type Shown = Status | "flaky";

export interface LogEntry {
	source: string;
	level: string; // "error" or "warning"
	message: string;
	at?: number; // seconds into the test
}

export interface StepTiming {
	name: string;
	seconds: number;
}

export interface TraceEntry {
	client: number;
	command: string;
	detail: string; // as the test wrote it: getByText("Buy").click()
	at: number; // seconds into the test
	seconds: number;
	ok: boolean;
	error?: string;
	screen?: string;
}

/** What one earlier attempt did; "missing" when its file did not run in that attempt. */
export interface Earlier {
	status: Status | "missing";
	seconds: number;
	error?: string;
}

export interface TestResult {
	name: string; // with its describe blocks: "shop › buying › takes the coins"
	status: Status;
	seconds: number;
	error?: string;
	line?: number;
	snapshot?: string; // the failing player's screen, as text
	steps: StepTiming[];
	logs: LogEntry[];
	flaky?: boolean;
	earlier?: Earlier[];
	trace?: TraceEntry[];
	traceDropped?: number;
}

export interface FileResult {
	file: string;
	tests: TestResult[];
	error?: string; // the file did not run at all
	logs: LogEntry[];
	seconds: number;
	attempts?: number;
	kind?: string;
	// seconds per phase of a Studio run: launch, wait, start, join, tests, teardown (an integration
	// session's are on its first file); a phase the run died before is left out
	timings?: Record<string, number>;
}

export interface Snippet {
	start: number;
	lines: string[];
}

export interface Environment {
	playthrough?: string;
	lune?: string;
	os?: string;
	arch?: string;
	commit?: string;
	branch?: string;
	ci?: string;
	job?: string;
	workers?: number;
	retries?: number;
	shard?: string;
	filter?: string;
	placeBuild?: number; // seconds to build the test place, once per run
}

export interface CoverageFile {
	file: string;
	covered: number;
	total: number;
	fc: number; // functions called
	ft: number;
	bc: number; // branch arms taken
	bt: number;
	unrun: number; // lines not run
	ranges: string; // "12, 31-35"
}

export interface CoverageView {
	percent: number;
	covered: number;
	total: number;
	functionsCovered: number;
	functionsTotal: number;
	branchesCovered: number;
	branchesTotal: number;
	threshold: number; // [coverage] lines
	minimums?: { functions: number; branches: number; perFile: number };
	watermarks: number[]; // [low, high]
	html: boolean; // false: the files are left out ([coverage] formats has no "html")
	files: CoverageFile[];
	from?: number; // carried from the run that started then; this run measured none
}

export interface Run {
	kind: string;
	startedAt: number;
	seconds: number;
	shards: number;
	results: FileResult[];
	coverage?: CoverageView;
	snippets: Record<string, Snippet>; // "file:line"
	environment?: Environment;
}

export interface CompactRun {
	at: number;
	seconds: number;
	passed: number;
	failed: number;
	flaky: number;
	skipped: number;
	broken: number;
	s: string; // a letter per id: p passed, f failed, k flaky, s skipped, "." not in the run
	d: number[]; // each test's time in ms
	// lines, functions, branches as [covered, total]; n: per history file, covered, total (-1 when not measured)
	c?: { l: number[]; f: number[]; b: number[]; n: number[] };
}

export interface CompactHistory {
	ids: string[];
	files: string[];
	runs: CompactRun[];
}

export interface Model {
	project: string;
	root?: string;
	generatedAt?: number;
	traceFile?: string;
	runs: Record<string, Run>;
	history: Record<string, CompactHistory>;
}

/** One covered file's detail, read when the file opens. */
export interface FileDetail {
	c: number[]; // line, count pairs
	f: { name: string; line: number; calls: number }[];
	b: [line: number, arm: number, taken: number][];
	s: string; // the source
}

export type Details = Record<string, Record<string, FileDetail>>; // kind -> file -> detail
