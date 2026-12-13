import test from "node:test";
import assert from "node:assert/strict";
import * as fs from "fs";
import * as os from "os";
import * as path from "path";
import { runJson } from "../../generate/engine";
import { clientNames, fromJson, isE2eSpec, offers, slotAt, type Targets } from "../../generate/targets";

const targets: Targets = {
	version: 1,
	at: 0,
	locators: [
		{ code: 'getByTestId("open-shop")', role: "button", label: "Shop", testId: "open-shop", text: "Shop", name: "Open", gui: "Hud", path: "Open", visible: true },
		{ code: 'getByRole("button", { name = "Buy", exact = true })', role: "button", label: "Buy", text: "Buy", name: "Buy", gui: "Shop", path: "Window > Buy", visible: false },
		{ code: 'getByName("Name")', role: "textbox", label: "Name", text: "Your name", name: "Name", gui: "Hud", path: "Name", visible: true },
	],
	remotes: [
		{ name: "ReplicatedStorage.Remotes.Buy", class: "RemoteEvent", path: "ReplicatedStorage.Remotes.Buy" },
		{ name: "shop.get", class: "RemoteFunction", path: "ReplicatedStorage.remo.container.shop.get" },
	],
	prompts: [{ path: "Workspace.Kiosk.Prompt", label: "Open Kiosk", find: "k", call: "triggerPrompt(k)" }],
	clickDetectors: [],
	tools: [{ path: "StarterPack.Sword", label: "Sword", find: "s" }],
	tests: [{ name: "clicking Shop opens what it should", kind: "button", code: "test()", snippet: "test(${1:x})" }],
};

test("isE2eSpec: .e2e files anywhere, specs in the e2e folder, nothing else", () => {
	assert.ok(isE2eSpec("src/Buy.e2e.luau"));
	assert.ok(isE2eSpec("tests/e2e/shop/Buy.spec.luau"));
	assert.ok(isE2eSpec("e2e/Buy.spec.luau", "e2e"));
	assert.ok(isE2eSpec("specs/e2e/Buy.test.luau", "./specs/e2e/**"));
	assert.ok(!isE2eSpec("tests/unit/Buy.spec.luau"));
	assert.ok(!isE2eSpec("tests/e2e/helpers.luau"));
	assert.ok(!isE2eSpec("e2e/Buy.spec.luau", "**/*.spec.luau"));
});

test("slotAt tells a string argument, a client's method and a test apart", () => {
	const clients = clientNames("local player = session:client(1)\nlocal other = session : client(2)");
	assert.deepEqual(clients, ["player", "other"]);
	assert.deepEqual(slotAt('\tplayer:getByTestId("op', clients), { kind: "string", method: "getByTestId", typed: "op" });
	assert.deepEqual(slotAt('player:getByRole("bu', clients), { kind: "string", method: "role", typed: "bu" });
	assert.deepEqual(slotAt('player:getByRole("button", { name = "B', clients), { kind: "string", method: "getByRole", typed: "B" });
	assert.deepEqual(slotAt('session:waitForRemoteEvent("', clients), { kind: "string", method: "waitForRemoteEvent", typed: "" });
	assert.deepEqual(slotAt("\tplayer:get", clients), { kind: "client", typed: "get" });
	assert.deepEqual(slotAt("\tsession:client(1):", clients), { kind: "client", typed: "" });
	assert.equal(slotAt("\tsession:", clients), undefined);
	assert.equal(slotAt("\tstring:", clients), undefined);
	assert.deepEqual(slotAt("\tte", clients), { kind: "test", typed: "te" });
	assert.equal(slotAt("\tlocal te", clients), undefined);
});

test("offers: locators, remotes and prompts after a client; the survey's strings inside one", () => {
	const labels = (slot: ReturnType<typeof slotAt>) => offers(targets, slot).map((offer) => offer.label);
	assert.deepEqual(labels({ kind: "client", typed: "" }), [
		'getByTestId("open-shop")',
		'getByRole("button", { name = "Buy", exact = true })',
		'getByName("Name")',
		'fireServer("ReplicatedStorage.Remotes.Buy")',
		'invokeServer("shop.get")',
		"triggerPrompt(k)",
	]);
	assert.deepEqual(labels({ kind: "string", method: "getByTestId", typed: "" }), ["open-shop"]);
	assert.deepEqual(labels({ kind: "string", method: "getByText", typed: "" }), ["Shop", "Buy"]);
	assert.deepEqual(labels({ kind: "string", method: "getByName", typed: "" }), ["Open", "Buy", "Name"]);
	assert.deepEqual(labels({ kind: "string", method: "fireServer", typed: "" }), ["ReplicatedStorage.Remotes.Buy"]);
	assert.deepEqual(labels({ kind: "string", method: "invokeServer", typed: "" }), ["shop.get"]);
	assert.ok(labels({ kind: "string", method: "role", typed: "" }).includes("textbox"));
	const hidden = offers(targets, { kind: "client", typed: "" })[1];
	assert.equal(hidden.detail, "button: Shop > Window > Buy (hidden on join)");
	const [whole] = offers(targets, { kind: "test", typed: "te" });
	assert.deepEqual(whole, {
		label: "test: clicking Shop opens what it should",
		insert: "test(${1:x})",
		detail: "Playthrough: a button test from the survey",
		snippet: true,
		preview: "test()",
		filter: "test clicking Shop opens what it should",
	});
});

// One engine: the real CLI, from source, on a survey saved in a temporary report folder. Skipped without Lune.
const repo = path.resolve(__dirname, "../../../../..");
const lune = ["lune", "run", "packages/cli/src/main.luau", "--"];
const hasLune = (process.env.PATH ?? "").split(path.delimiter).some((folder) => /rokit|lune/i.test(folder));

test("survey --cached --targets --json - from the CLI, and its error with no survey", { skip: !hasLune && "lune is not on PATH" }, async () => {
	const folder = fs.mkdtempSync(path.join(os.tmpdir(), "playthrough-targets-"));
	const config = path.join(folder, "playthrough.toml");
	fs.writeFileSync(config, `[report]\nfolder = ${JSON.stringify(folder.split(path.sep).join("/"))}\n`);
	const argv = ["survey", "--cached", "--targets", "--json", "-", "--config", config];
	const options = { cwd: repo, env: process.env };
	try {
		await assert.rejects(runJson(lune, argv, options), /no saved survey/);
		const survey = {
			version: 1,
			at: 7,
			project: "default.project.json",
			remotes: [{ path: ["ReplicatedStorage", "Buy"], class: "RemoteEvent" }],
			prompts: [],
			clickDetectors: [],
			guis: [{ name: "Hud", enabled: true, buttons: [{ name: "Open", path: "Open", text: "Shop", testId: "open-shop", visible: true }], inputs: [] }],
			dataStores: [],
			modules: [],
			tools: [],
			spawns: [],
			starterGuis: [],
		};
		fs.writeFileSync(path.join(folder, "survey.json"), JSON.stringify(survey));
		const found = fromJson(await runJson<Targets>(lune, argv, options));
		assert.equal(found.at, 7);
		assert.deepEqual(found.prompts, []);
		assert.deepEqual(offers(found, { kind: "string", method: "getByTestId", typed: "" }).map((offer) => offer.label), ["open-shop"]);
		assert.deepEqual(offers(found, { kind: "string", method: "fireServer", typed: "" }).map((offer) => offer.label), ["ReplicatedStorage.Buy"]);
		assert.match(found.tests[0].snippet, /^test\("clicking Shop \$\{1:opens what it should\}"/);
	} finally {
		fs.rmSync(folder, { recursive: true, force: true });
	}
});
