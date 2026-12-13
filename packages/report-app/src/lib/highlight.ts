// Luau source as tokens, one list per line, for the coverage source view. A token that spans lines
// (a long comment or string) is split at each line break.
export type Token = [text: string, cls: string];

const KEYWORDS = /^(and|break|continue|do|else|elseif|end|export|false|for|function|if|in|local|nil|not|or|repeat|return|then|true|type|typeof|until|while)$/;
const TOKEN =
	/(--\[(=*)\[[\s\S]*?\]\2\]|--[^\n]*)|(\[(=*)\[[\s\S]*?\]\4\]|"(?:[^"\\\n]|\\[\s\S])*"|'(?:[^'\\\n]|\\[\s\S])*'|`(?:[^`\\]|\\[\s\S])*`)|(\b0[xX][\dA-Fa-f_]+\b|\b0[bB][01_]+\b|(?:\b\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:[eE][+-]?\d+)?\b)|([A-Za-z_]\w*)(?=(\s*\()?)/g;

export function highlight(source: string): Token[][] {
	const lines: Token[][] = [[]];
	const put = (text: string, cls: string) =>
		text.split("\n").forEach((piece, i) => {
			if (i > 0) lines.push([]);
			if (piece) lines[lines.length - 1].push([piece, cls]);
		});
	let at = 0, m: RegExpExecArray | null;
	TOKEN.lastIndex = 0;
	while ((m = TOKEN.exec(source))) {
		if (m.index > at) put(source.slice(at, m.index), "");
		put(m[0], m[1] ? "cm" : m[3] ? "str" : m[5] ? "num" : KEYWORDS.test(m[6]) ? "kw" : m[7] ? "fn" : "");
		at = m.index + m[0].length;
		if (!m[0].length) TOKEN.lastIndex++;
	}
	put(source.slice(at), "");
	return lines;
}
