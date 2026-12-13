import * as vscode from "vscode";
import { registerCommands } from "./commands";
import { Serve } from "./tasks";
import { Tests } from "./testing/controller";
import { Runner } from "./testing/runner";

export function activate(context: vscode.ExtensionContext) {
	const tests = new Tests();
	const runner = new Runner(tests);
	const serve = new Serve();
	context.subscriptions.push(tests, serve, ...registerCommands(tests, runner, serve));
	tests.discover();
}

export function deactivate() {}
