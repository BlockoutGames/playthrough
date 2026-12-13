// The commands package.json contributes.

import * as vscode from "vscode";
import * as path from "path";
import { capture } from "./cli/process";
import { project, settings, messageOf } from "./config/settings";
import { runTask, type Serve } from "./tasks";
import type { Tests } from "./testing/controller";
import type { Runner } from "./testing/runner";
import { nodeAt } from "./testing/tree";

export function registerCommands(tests: Tests, runner: Runner, serve: Serve): vscode.Disposable[] {
	/** The spec file entry of the active editor. */
	const fileOfEditor = () => {
		const editor = vscode.window.activeTextEditor;
		const folder = project();
		if (!editor || !folder) return undefined;
		const file = path.relative(folder.uri.fsPath, editor.document.uri.fsPath).split(path.sep).join("/");
		const entry = tests.get(file);
		if (!entry) {
			vscode.window.showInformationMessage("This file is not a Playthrough spec.");
			return undefined;
		}
		return { entry, editor };
	};

	const showReport = async () => {
		const folder = project();
		if (!folder) return;
		try {
			const { argv, env } = settings();
			await capture(argv, "show-report", { cwd: folder.uri.fsPath, env: { ...process.env, ...env } });
		} catch (error) {
			vscode.window.showErrorMessage(messageOf(error));
		}
	};

	return [
		vscode.commands.registerCommand("playthrough.runFile", () => {
			const found = fileOfEditor();
			if (found) runner.runNow([found.entry.item]);
		}),
		vscode.commands.registerCommand("playthrough.runAtCursor", () => {
			const found = fileOfEditor();
			if (!found) return;
			const node = nodeAt(found.entry.node, found.editor.selection.active.line + 1);
			runner.runNow([tests.get(node.id)?.item ?? found.entry.item]);
		}),
		vscode.commands.registerCommand("playthrough.rerunFailed", () => runner.runNow(undefined, { lastFailed: true })),
		vscode.commands.registerCommand("playthrough.showReport", showReport),
		vscode.commands.registerCommand("playthrough.init", () => runTask("init")),
		vscode.commands.registerCommand("playthrough.doctor", () => runTask("doctor")),
		vscode.commands.registerCommand("playthrough.startServe", () => serve.start()),
		vscode.commands.registerCommand("playthrough.stopServe", () => serve.stop()),
		vscode.commands.registerCommand("playthrough.toggleServe", () => serve.toggle()),
	];
}
