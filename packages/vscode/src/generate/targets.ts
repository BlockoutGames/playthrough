// Completion in end-to-end specs from the game's last survey: what `playthrough survey --cached
// --targets --json -` prints, and what to offer where the cursor is. No vscode import, so the
// tests run in plain Node.

export interface Locator {
	code: string;
	role: "button" | "textbox";
	label: string;
	testId?: string;
	text?: string;
	name: string;
	gui: string;
	path: string;
	visible: boolean;
}

export interface Found {
	path: string;
	label: string;
	find: string;
	call?: string;
}

/** `playthrough survey --cached --targets --json -`. */
export interface Targets {
	version: number;
	at: number;
	locators: Locator[];
	remotes: { name: string; class: string; path: string }[];
	prompts: Found[];
	clickDetectors: Found[];
	tools: Found[];
	tests: { name: string; kind: string; code: string; snippet: string }[];
}

const LISTS = ["locators", "remotes", "prompts", "clickDetectors", "tools", "tests"] as const;

/** The CLI's JSON as Targets: Lune writes an empty list as {}. */
export function fromJson(raw: Targets): Targets {
	const out = { ...raw };
	for (const key of LISTS) (out[key] as unknown[]) = Array.isArray(raw[key]) ? raw[key] : [];
	return out;
}

export interface Offer {
	label: string;
	insert: string;
	detail: string;
	snippet?: boolean;
	/** A whole test's code, to show beside it. */
	preview?: string;
	/** What the editor matches the typed word against. */
	filter?: string;
}

/**
 * Whether a spec file (a path from the project root) is end-to-end: a .e2e file anywhere, or a
 * .spec/.test file in the [run] specs folder (default tests/e2e).
 * shortcut: a glob setting counts by its folder before the first wildcard.
 */
export function isE2eSpec(file: string, specs = "tests/e2e"): boolean {
	if (/\.e2e\.luau?$/.test(file)) return true;
	if (!/\.(spec|test)\.luau?$/.test(file)) return false;
	const folder = specs.split(/[*?[]/)[0].replace(/\\/g, "/").replace(/^\.\//, "").replace(/\/+$/, "");
	return folder !== "" && file.startsWith(folder + "/");
}

/** Methods whose first argument is a string the survey knows. */
const STRING_METHODS = /:(getByTestId|getByText|getByName|getByRole|fireServer|invokeServer|waitForRemoteEvent|remoteEvents)\(\s*("[^"]*"\s*,\s*\{[^}]*\bname\s*=\s*)?"([^"]*)$/;

/** getByRole's roles, as the runtime's Query knows them. */
const ROLES = ["button", "textbox", "text", "image", "list", "frame", "video", "viewport"];

export type Slot =
	| { kind: "string"; method: string; typed: string }
	| { kind: "client"; typed: string }
	| { kind: "test"; typed: string }
	| undefined;

/**
 * What the text before the cursor asks for: a string argument the survey knows (a test id, a
 * remote's name), a method of a client handle (a locator, a remote, a prompt), or a whole test.
 * `clients` are the names the spec gives client handles (`local player = session:client(1)`).
 */
export function slotAt(before: string, clients: string[]): Slot {
	const inString = STRING_METHODS.exec(before);
	if (inString) {
		const method = inString[1] === "getByRole" && !inString[2] ? "role" : inString[1];
		return { kind: "string", method, typed: inString[3] };
	}
	const method = /(\w+|:client\(\s*\d+\s*\))\s*:\s*(\w*)$/.exec(before);
	if (method) return method[1].startsWith(":client") || clients.includes(method[1]) ? { kind: "client", typed: method[2] } : undefined;
	const word = /^\s*(\w+)$/.exec(before);
	if (word && "test".startsWith(word[1].toLowerCase())) return { kind: "test", typed: word[1] };
	return undefined;
}

/** The locals a spec assigns a client handle to. */
export function clientNames(text: string): string[] {
	return [...text.matchAll(/local\s+(\w+)\s*=\s*\w+\s*:\s*client\(/g)].map((match) => match[1]);
}

const where = (locator: Locator) => `${locator.gui} > ${locator.path}${locator.visible ? "" : " (hidden on join)"}`;
const unique = (offers: Offer[]) => [...new Map(offers.map((offer) => [offer.label, offer])).values()];

/** What to offer in a slot. */
export function offers(targets: Targets, slot: Slot): Offer[] {
	if (!slot) return [];
	if (slot.kind === "test") {
		return targets.tests.map((test) => ({
			label: `test: ${test.name}`,
			insert: test.snippet,
			detail: `Playthrough: a ${test.kind} test from the survey`,
			snippet: true,
			preview: test.code,
			filter: `test ${test.name}`,
		}));
	}
	if (slot.kind === "client") {
		return unique([
			...targets.locators.map((locator) => ({ label: locator.code, insert: locator.code, detail: `${locator.role}: ${where(locator)}` })),
			...targets.remotes.map((remote) => {
				const code = `${remote.class === "RemoteFunction" ? "invokeServer" : "fireServer"}(${JSON.stringify(remote.name)})`;
				return { label: code, insert: code, detail: `${remote.class}: ${remote.path}` };
			}),
			...[...targets.prompts, ...targets.clickDetectors]
				.filter((found) => found.call)
				.map((found) => ({ label: found.call!, insert: found.call!, detail: `${found.label}: ${found.path}` })),
		]);
	}
	const strings = (values: [string | undefined, string][]) =>
		unique(values.filter((value): value is [string, string] => !!value[0]).map(([value, detail]) => ({ label: value, insert: value, detail })));
	switch (slot.method) {
		case "role":
			return ROLES.map((role) => ({ label: role, insert: role, detail: "getByRole role" }));
		case "getByTestId":
			return strings(targets.locators.map((locator) => [locator.testId, `${locator.role}: ${where(locator)}`]));
		case "getByText":
		case "getByRole":
			// A text box's survey text is its placeholder, which locators do not match.
			return strings(targets.locators.filter((locator) => locator.role === "button").map((locator) => [locator.text, `button: ${where(locator)}`]));
		case "getByName":
			return strings(targets.locators.map((locator) => [locator.name, `${locator.role}: ${where(locator)}`]));
		case "invokeServer":
			return strings(targets.remotes.filter((remote) => remote.class === "RemoteFunction").map((remote) => [remote.name, remote.path]));
		default:
			return strings(targets.remotes.filter((remote) => remote.class !== "RemoteFunction").map((remote) => [remote.name, `${remote.class}: ${remote.path}`]));
	}
}
