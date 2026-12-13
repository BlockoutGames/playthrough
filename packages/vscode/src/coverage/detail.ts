// Reads the project's lcov.info and turns it into VS Code's file coverage.

import * as vscode from "vscode";
import * as fs from "fs";
import * as path from "path";
import { parseLcov, type FileCoverage } from "./lcov";
import { coverageFolder } from "../config/toml";

// Kept for loadDetailedCoverage, which VS Code calls only when a file is opened.
const details = new WeakMap<vscode.FileCoverage, vscode.FileCoverageDetail[]>();

/** Adds the project's lcov.info to `into`, or says where it looked. */
export function readCoverage(cwd: string, into: Map<string, FileCoverage>, output: (text: string) => void) {
	const toml = path.join(cwd, "playthrough.toml");
	const file = path.join(cwd, coverageFolder(fs.existsSync(toml) ? fs.readFileSync(toml, "utf8") : ""), "lcov.info");
	if (fs.existsSync(file)) parseLcov(fs.readFileSync(file, "utf8"), into);
	else output(`\nNo coverage found at ${file}\n`);
}

export function fileCoverage(uri: vscode.Uri, data: FileCoverage): vscode.FileCoverage {
	const detail = detailsOf(data);
	const coverage = vscode.FileCoverage.fromDetails(uri, detail);
	details.set(coverage, detail);
	return coverage;
}

export const loadDetailedCoverage = async (_run: vscode.TestRun, coverage: vscode.FileCoverage) => details.get(coverage) ?? [];

/** Turns one file's lcov data into VS Code's statements, branches and functions. */
function detailsOf(data: FileCoverage): vscode.FileCoverageDetail[] {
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
