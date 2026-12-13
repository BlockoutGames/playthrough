import * as vscode from "vscode";
import * as fs from "fs";
import * as os from "os";
import * as path from "path";
import { splitCommand, runArgs, tomlString, type Kind } from "./cli";
import { buildTree, SEPARATOR, type Node } from "./tree";
import { mapResults, type Results } from "./results";
import { parseLcov, type FileCoverage } from "./lcov";
import { start, resolveCommand, notFound } from "./process";

const WATCHED = "**/{playthrough.toml,*.e2e.luau,*.spec.luau,*.spec.lua,*.test.luau,*.test.lua}";

const messageOf = (error: unknown) => (error instanceof Error ? error.message : String(error));

/** The workspace folder with playthrough.toml, else the first one; none until it is trusted. */
function project(): vscode.WorkspaceFolder | undefined {
	// Running specs runs the workspace's code, so nothing starts in an untrusted one.
	if (!vscode.workspace.isTrusted) return undefined;
	const folders = vscode.workspace.workspaceFolders ?? [];
	// shortcut: one project per window; multi-root workspaces use the first folder with a config.
	return folders.find((folder) => fs.existsSync(path.join(folder.uri.fsPath, "playthrough.toml"))) ?? folders[0];
}

function settings(): { argv: string[]; env: Record<string, string> } {
	const config = vscode.workspace.getConfiguration("playthrough");
	const argv = splitCommand(config.get<string>("command") || "playthrough");
	if (argv.length === 0) throw new Error("playthrough.command is empty");
	return { argv, env: config.get<Record<string, string>>("env") ?? {} };
}

interface Entry {
	item: vscode.TestItem;
	node: Node;
	kind: Kind;
}

export function activate(context: vscode.ExtensionContext) {
	const controller = vscode.tests.createTestController("playthrough", "Playthrough");
	context.subscriptions.push(controller);

	let items = new Map<string, Entry>();
	const coverageDetails = new WeakMap<vscode.FileCoverage, vscode.FileCoverageDetail[]>();

	async function discover() {
		const folder = project();
		if (!folder) return;
		const cwd = folder.uri.fsPath;
		try {
			const { argv, env } = settings();
			const { code, stdout, stderr } = await start([...argv, "list"], { cwd, env: { ...process.env, ...env } }).done;
			if (code !== 0) throw new Error(stderr.trim() || `playthrough list exited with code ${code}`);
			const next = new Map<string, Entry>();
			const toItem = (node: Node, kind: Kind): vscode.TestItem => {
				const uri = node.file ? vscode.Uri.file(path.join(cwd, node.file)) : undefined;
				const item = controller.createTestItem(node.id, node.label, uri);
				if (node.line) item.range = new vscode.Range(node.line - 1, 0, node.line - 1, 0);
				if (node.error) item.error = node.error;
				if (node.skip) item.description = "skipped";
				item.children.replace(node.children.map((child) => toItem(child, kind)));
				next.set(node.id, { item, node, kind });
				return item;
			};
			const groups = buildTree(JSON.parse(stdout));
			controller.items.replace(groups.map((group) => toItem(group, group.id === "group:unit" ? "unit" : "e2e")));
			items = next;
		} catch (error) {
			const item = controller.createTestItem("error", "Playthrough could not list the tests");
			item.error = messageOf(error);
			controller.items.replace([item]);
			items = new Map();
		}
	}

	let timer: NodeJS.Timeout | undefined;
	const refreshSoon = () => {
		clearTimeout(timer);
		timer = setTimeout(discover, 500);
	};
	const watcher = vscode.workspace.createFileSystemWatcher(WATCHED);
	watcher.onDidChange(refreshSoon);
	watcher.onDidCreate(refreshSoon);
	watcher.onDidDelete(refreshSoon);
	context.subscriptions.push(watcher, { dispose: () => clearTimeout(timer) });
	controller.refreshHandler = discover;
	discover();

	async function runTests(
		request: vscode.TestRunRequest,
		token: vscode.CancellationToken,
		mode: { coverage?: boolean; lastFailed?: boolean },
	) {
		const folder = project();
		if (!folder) return;
		const cwd = folder.uri.fsPath;
		const run = controller.createTestRun(request);
		// TestRun.token is newer than 1.90's types; it cancels a run a command started.
		const runToken = (run as { token?: vscode.CancellationToken }).token;
		const cancelled = () => token.isCancellationRequested || runToken?.isCancellationRequested === true;
		const output = (text: string) => run.appendOutput(text.replace(/\r?\n/g, "\r\n"));
		const excluded = new Set(request.exclude ?? []);
		const chosen: vscode.TestItem[] = [];
		if (request.include) chosen.push(...request.include);
		else controller.items.forEach((item) => chosen.push(item));

		const collectLeaves = (item: vscode.TestItem, into: Map<string, vscode.TestItem>) => {
			if (excluded.has(item)) return;
			if (items.get(item.id)?.node.kind === "test") into.set(item.id, item);
			item.children.forEach((child) => collectLeaves(child, into));
		};

		const coverage = new Map<string, FileCoverage>();
		let config: ReturnType<typeof settings> | undefined;
		let settingsError = "";
		try {
			config = settings();
		} catch (error) {
			settingsError = messageOf(error);
		}

		for (const kind of ["unit", "e2e"] as const) {
			const picked = chosen.filter((item) => items.get(item.id)?.kind === kind);
			if (picked.length === 0 || cancelled()) continue;
			const leaves = new Map<string, vscode.TestItem>();
			picked.forEach((item) => collectLeaves(item, leaves));

			const json = path.join(os.tmpdir(), `playthrough-${process.pid}-${Date.now()}-${kind}.json`);
			const nodes = picked.flatMap((item) => items.get(item.id)?.node ?? []);
			const single = nodes.length === 1 ? nodes[0] : undefined;
			const files =
				mode.lastFailed || nodes.some((node) => node.kind === "group") ? [] : [...new Set(nodes.map((node) => node.file ?? ""))];
			const args = runArgs({
				kind,
				files,
				test: single?.kind === "test" ? single.name : undefined,
				// A block's tests are the names that start with its own.
				grep: single?.kind === "describe" ? single.name + SEPARATOR : undefined,
				lastFailed: mode.lastFailed,
				coverage: mode.coverage,
				json,
			});
			if (!mode.lastFailed) leaves.forEach((item) => run.enqueued(item));

			const failAll = (text: string) => {
				const message = new vscode.TestMessage(text);
				if (leaves.size === 0) picked.forEach((item) => run.errored(item, message));
				leaves.forEach((item) => run.errored(item, message));
			};
			if (!config) {
				failAll(settingsError);
				continue;
			}
			const env = { ...process.env, FORCE_COLOR: "1", ...config.env };
			const child = start([...config.argv, ...args], { cwd, env, onOutput: output });
			const subscriptions = [token.onCancellationRequested(child.kill)];
			if (runToken) subscriptions.push(runToken.onCancellationRequested(child.kill));
			try {
				const { code, stderr } = await child.done;
				if (cancelled()) continue;
				if (!fs.existsSync(json)) {
					failAll(stderr.trim() || `playthrough exited with code ${code} and wrote no results`);
					continue;
				}
				report(run, mapResults(JSON.parse(fs.readFileSync(json, "utf8"))), leaves, cwd);
				if (mode.coverage) readCoverage(cwd, coverage, output);
			} catch (error) {
				failAll(messageOf(error));
			} finally {
				subscriptions.forEach((subscription) => subscription.dispose());
				fs.rmSync(json, { force: true });
			}
		}
		for (const [file, data] of coverage) {
			const uri = vscode.Uri.file(path.isAbsolute(file) ? file : path.join(cwd, file));
			const details = coverageOf(data);
			const fileCoverage = vscode.FileCoverage.fromDetails(uri, details);
			coverageDetails.set(fileCoverage, details);
			run.addCoverage(fileCoverage);
		}
		run.end();
	}

	function report(run: vscode.TestRun, results: Results, leaves: Map<string, vscode.TestItem>, cwd: string) {
		for (const outcome of results.tests) {
			// Tests outside the request ran only because they share its file.
			const item = leaves.get(outcome.id);
			if (!item) continue;
			if (outcome.status === "passed") run.passed(item, outcome.duration);
			else if (outcome.status === "skipped") run.skipped(item);
			else {
				const message = new vscode.TestMessage(outcome.error ?? "failed");
				if (outcome.line) {
					const uri = vscode.Uri.file(path.join(cwd, outcome.file));
					message.location = new vscode.Location(uri, new vscode.Position(outcome.line - 1, 0));
				}
				run.failed(item, message, outcome.duration);
			}
		}
		for (const { file, error } of results.fileErrors) {
			const message = new vscode.TestMessage(error);
			const inFile = [...leaves.values()].filter((item) => items.get(item.id)?.node.file === file);
			const fileItem = items.get(file)?.item;
			if (inFile.length > 0) inFile.forEach((item) => run.failed(item, message));
			else if (fileItem) run.errored(fileItem, message);
		}
	}

	function readCoverage(cwd: string, into: Map<string, FileCoverage>, output: (text: string) => void) {
		const toml = path.join(cwd, "playthrough.toml");
		const text = fs.existsSync(toml) ? fs.readFileSync(toml, "utf8") : "";
		// The CLI's default: the coverage folder inside the report folder.
		const dir =
			tomlString(text, "coverage", "folder") ||
			path.join(tomlString(text, "report", "folder") || ".playthrough", "coverage");
		const file = path.join(cwd, dir, "lcov.info");
		if (fs.existsSync(file)) parseLcov(fs.readFileSync(file, "utf8"), into);
		else output(`\nNo coverage found at ${file}\n`);
	}

	const runProfile = controller.createRunProfile(
		"Run",
		vscode.TestRunProfileKind.Run,
		(request, token) => runTests(request, token, {}),
		true,
	);
	const coverageProfile = controller.createRunProfile(
		"Run with coverage",
		vscode.TestRunProfileKind.Coverage,
		(request, token) => runTests(request, token, { coverage: true }),
		true,
	);
	coverageProfile.loadDetailedCoverage = async (_run, fileCoverage) => coverageDetails.get(fileCoverage) ?? [];

	const runNow = (include: vscode.TestItem[] | undefined, mode: { lastFailed?: boolean } = {}) => {
		const source = new vscode.CancellationTokenSource();
		runTests(new vscode.TestRunRequest(include, undefined, runProfile), source.token, mode).finally(() => source.dispose());
	};

	/** The spec file item of the active editor. */
	const fileItemOfEditor = () => {
		const editor = vscode.window.activeTextEditor;
		const folder = project();
		if (!editor || !folder) return undefined;
		const file = path.relative(folder.uri.fsPath, editor.document.uri.fsPath).split(path.sep).join("/");
		const item = items.get(file)?.item;
		if (!item) {
			vscode.window.showInformationMessage("This file is not a Playthrough spec.");
			return undefined;
		}
		return { item, editor };
	};

	// Serve runs as a task, so it has its own terminal and Stop can end it.
	let serving: vscode.TaskExecution | undefined;
	const status = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Left);
	status.command = "playthrough.toggleServe";
	const showStatus = () => {
		status.text = serving ? "$(radio-tower) Playthrough: serving" : "$(debug-start) Playthrough: serve";
		status.tooltip = serving ? "Stop playthrough serve" : "Start playthrough serve for the Studio plugin";
		status.show();
	};
	showStatus();

	const runTask = async (subcommand: string) => {
		const folder = project();
		if (!folder) {
			vscode.window.showErrorMessage("Open a trusted folder to use Playthrough.");
			return undefined;
		}
		try {
			const { argv, env } = settings();
			const cwd = folder.uri.fsPath;
			const file = resolveCommand(argv[0], { cwd, env: { ...process.env, ...env } });
			if (!file) throw notFound(argv[0]);
			const execution = new vscode.ProcessExecution(file, [...argv.slice(1), subcommand], { cwd, env });
			const task = new vscode.Task({ type: "playthrough", command: subcommand }, folder, subcommand, "playthrough", execution);
			return await vscode.tasks.executeTask(task);
		} catch (error) {
			vscode.window.showErrorMessage(messageOf(error));
			return undefined;
		}
	};
	const startServe = async () => {
		if (!serving) serving = await runTask("serve");
		showStatus();
	};
	const stopServe = () => serving?.terminate();

	context.subscriptions.push(
		status,
		vscode.tasks.onDidEndTask((event) => {
			const { type, command } = event.execution.task.definition;
			if (type === "playthrough" && command === "serve") {
				serving = undefined;
				showStatus();
			}
		}),
		vscode.commands.registerCommand("playthrough.runFile", () => {
			const found = fileItemOfEditor();
			if (found) runNow([found.item]);
		}),
		vscode.commands.registerCommand("playthrough.runAtCursor", () => {
			const found = fileItemOfEditor();
			if (!found) return;
			const cursor = found.editor.selection.active.line;
			let best = found.item;
			const visit = (item: vscode.TestItem) => {
				// Ties go to the deeper item: a block's line is its first test's.
				const line = item.range?.start.line;
				if (line !== undefined && line <= cursor && line >= (best.range?.start.line ?? -1)) best = item;
				item.children.forEach(visit);
			};
			found.item.children.forEach(visit);
			runNow([best]);
		}),
		vscode.commands.registerCommand("playthrough.rerunFailed", () => runNow(undefined, { lastFailed: true })),
		vscode.commands.registerCommand("playthrough.showReport", async () => {
			const folder = project();
			if (!folder) return;
			try {
				const { argv, env } = settings();
				const { code, stderr } = await start([...argv, "show-report"], {
					cwd: folder.uri.fsPath,
					env: { ...process.env, ...env },
				}).done;
				if (code !== 0) throw new Error(stderr.trim() || `playthrough show-report exited with code ${code}`);
			} catch (error) {
				vscode.window.showErrorMessage(messageOf(error));
			}
		}),
		vscode.commands.registerCommand("playthrough.init", () => runTask("init")),
		vscode.commands.registerCommand("playthrough.doctor", () => runTask("doctor")),
		vscode.commands.registerCommand("playthrough.startServe", startServe),
		vscode.commands.registerCommand("playthrough.stopServe", stopServe),
		vscode.commands.registerCommand("playthrough.toggleServe", () => (serving ? stopServe() : startServe())),
	);
}

/** Turns one file's lcov data into VS Code's statements, branches and functions. */
function coverageOf(data: FileCoverage): vscode.FileCoverageDetail[] {
	const statements = new Map<number, vscode.StatementCoverage>();
	for (const [line, hits] of data.lines) {
		statements.set(line, new vscode.StatementCoverage(hits, new vscode.Position(line - 1, 0), []));
	}
	for (const branch of data.branches.values()) {
		let statement = statements.get(branch.line);
		if (!statement) {
			statement = new vscode.StatementCoverage(0, new vscode.Position(branch.line - 1, 0), []);
			statements.set(branch.line, statement);
		}
		statement.branches.push(new vscode.BranchCoverage(branch.taken, undefined, branch.label));
	}
	const declarations = [...data.functions].map(
		([name, entry]) => new vscode.DeclarationCoverage(name, entry.hits, new vscode.Position(entry.line - 1, 0)),
	);
	return [...statements.values(), ...declarations];
}

export function deactivate() {}
