--!strict
-- Finds where every statement of a Luau file starts, including those inside functions, for the
-- coverage instrumenter. It parses enough of Luau to know where statements begin and end:
-- expressions, function bodies, tables, if-expressions, compound assignment, `continue`, and type
-- annotations, casts and declarations. Types are stepped over and never counted (they do not
-- run), nor is code inside a `type function` (it runs while the code is checked).

local lexer = require("./lexer")

local statements = {}

export type Statement = { start: number, line: number }
-- A function: its name (or "<anonymous>"), the line it is written on, and where its body starts.
export type Function = { name: string, line: number, start: number }
-- One way through an `if` statement (lcov's BRDA): `block` numbers the `if`, `arm` is 0 for
-- `then`, then each `elseif`, then `else`. An `if` without `else` gets an implicit arm at its
-- `end`, so "never false" shows. shortcut: if-expressions and `and`/`or` are not branches here;
-- count them if users ask.
export type Branch = { line: number, block: number, arm: number, start: number, implicit: boolean }

type Token = lexer.Token

local BINARY = {
	["+"] = true,
	["-"] = true,
	["*"] = true,
	["/"] = true,
	["//"] = true,
	["%"] = true,
	["^"] = true,
	[".."] = true,
	["=="] = true,
	["~="] = true,
	["<"] = true,
	["<="] = true,
	[">"] = true,
	[">="] = true,
	["and"] = true,
	["or"] = true,
}

local COMPOUND = {
	["+="] = true,
	["-="] = true,
	["*="] = true,
	["/="] = true,
	["//="] = true,
	["%="] = true,
	["^="] = true,
	["..="] = true,
}

local BLOCK_END = { ["end"] = true, ["else"] = true, ["elseif"] = true, ["until"] = true }

local OPENERS = { ["("] = ")", ["{"] = "}", ["["] = "]", ["<"] = ">" }

-- Returns the statements of `source` in the order they appear, its functions in the order their
-- bodies start, and the arms of its `if` statements.
function statements.find(source: string): ({ Statement }, { Function }, { Branch })
	local tokens = lexer.tokenize(source)
	local position = 1
	local found: { Statement } = {}
	local functions: { Function } = {}
	local branches: { Branch } = {}
	local blocks = 0
	local counting = true

	local function peek(offset: number?): Token
		return tokens[math.min(position + (offset or 0), #tokens)]
	end

	-- Whether the token at `offset` is this keyword or symbol (or a name spelled so).
	local function is(value: string, offset: number?): boolean
		local token = peek(offset)
		return token.kind ~= "string" and token.kind ~= "eof" and token.value == value
	end

	local function advance(): Token
		local token = tokens[position]
		if position < #tokens then
			position += 1
		end
		return token
	end

	local function fail(expected: string): never
		local token = peek()
		local shown = if token.kind == "eof" then "the end of the file" else string.format("%q", token.value)
		error(`line {token.line}: expected {expected}, found {shown}`, 0)
	end

	local function expect(value: string)
		if not is(value) then
			fail(string.format("%q", value))
		end
		advance()
	end

	local function name(): Token
		if peek().kind ~= "name" then
			fail("a name")
		end
		return advance()
	end

	-- Skips a bracketed run of tokens: (...), {...}, [...], <...>, nesting included.
	local function skipBalanced()
		local open = advance().value
		local stack = { OPENERS[open] }
		while #stack > 0 do
			local token = advance()
			if token.kind == "eof" then
				fail(string.format("%q", stack[#stack]))
			elseif token.kind == "symbol" then
				local closer = OPENERS[token.value]
				if closer then
					table.insert(stack, closer)
				elseif token.value == stack[#stack] then
					table.remove(stack)
				end
			end
		end
	end

	-- Types are read only to step over them.
	local parseType: () -> ()

	local function typeAtom()
		local token = peek()
		if is("(") or is("{") then
			skipBalanced()
		elseif is("<") then
			skipBalanced() -- a generic function type: <T>(T) -> T
			typeAtom()
		elseif is("...") or is("|") or is("&") then
			-- A variadic type, or a leading separator: `type T = | "a" | "b"`.
			advance()
			typeAtom()
		elseif token.kind == "name" and token.value == "typeof" and is("(", 1) then
			advance()
			skipBalanced()
		elseif token.kind == "string" or is("nil") or is("true") or is("false") then
			advance()
		elseif token.kind == "name" then
			advance()
			while is(".") do
				advance()
				name()
			end
			if is("<") then
				skipBalanced()
			end
			if is("...") then
				advance() -- a generic pack: T...
			end
		else
			fail("a type")
		end
	end

	function parseType()
		typeAtom()
		while true do
			if is("?") then
				advance()
			elseif is("|") or is("&") or is("->") then
				advance()
				typeAtom()
			else
				return
			end
		end
	end

	local expression: () -> ()
	local block: () -> ()

	local function expressionList()
		expression()
		while is(",") do
			advance()
			expression()
		end
	end

	local function functionBody(label: string, line: number)
		if is("<") then
			skipBalanced()
		end
		expect("(")
		while not is(")") do
			if is("...") then
				advance()
			else
				name()
			end
			if is(":") then
				advance()
				parseType()
			end
			if is(",") then
				advance()
			elseif not is(")") then
				fail('"," or ")"')
			end
		end
		advance()
		if is(":") then
			advance()
			parseType()
		end
		if counting then
			table.insert(functions, { name = label, line = line, start = peek().start })
		end
		block()
		expect("end")
	end

	local function tableConstructor()
		expect("{")
		while not is("}") do
			if is("[") then
				advance()
				expression()
				expect("]")
				expect("=")
				expression()
			elseif peek().kind == "name" and is("=", 1) then
				advance()
				advance()
				expression()
			else
				expression()
			end
			if is(",") or is(";") then
				advance()
			elseif not is("}") then
				fail('"," or "}"')
			end
		end
		advance()
	end

	local function attributes()
		while is("@") do
			advance()
			if is("[") then
				skipBalanced() -- @[attribute(arguments)]
			else
				name()
			end
		end
	end

	local function arguments()
		if is("(") then
			advance()
			if not is(")") then
				expressionList()
			end
			expect(")")
		elseif is("{") then
			tableConstructor()
		elseif peek().kind == "string" then
			advance()
		else
			fail("arguments")
		end
	end

	local function isArguments(offset: number): boolean
		return is("(", offset) or is("{", offset) or peek(offset).kind == "string"
	end

	local function suffixed()
		if is("(") then
			advance()
			expression()
			expect(")")
		else
			name()
		end
		while true do
			if is(".") then
				advance()
				name()
			elseif is("[") then
				advance()
				expression()
				expect("]")
			elseif is(":") and peek(1).kind == "name" and isArguments(2) then
				advance()
				advance()
				arguments()
			elseif isArguments(0) then
				arguments()
			else
				return
			end
		end
	end

	local function simple()
		local token = peek()
		if token.kind == "number" or token.kind == "string" or is("nil") or is("true") or is("false") or is("...") then
			advance()
		elseif is("{") then
			tableConstructor()
		elseif is("@") then
			attributes()
			local keyword = peek()
			expect("function")
			functionBody("<anonymous>", keyword.line)
		elseif is("function") then
			local keyword = advance()
			functionBody("<anonymous>", keyword.line)
		elseif is("if") then
			advance()
			expression()
			expect("then")
			expression()
			while is("elseif") do
				advance()
				expression()
				expect("then")
				expression()
			end
			expect("else")
			expression()
		else
			suffixed()
		end
	end

	local function operand()
		while is("not") or is("-") or is("#") do
			advance()
		end
		simple()
		while is("::") do
			advance()
			parseType()
		end
	end

	function expression()
		operand()
		while peek().kind ~= "string" and BINARY[peek().value] do
			advance()
			operand()
		end
	end

	local function bindings()
		repeat
			if is(",") then
				advance()
			end
			name()
			if is(":") then
				advance()
				parseType()
			end
		until not is(",")
	end

	local function typeDeclaration()
		-- A type declaration is gone once the code is compiled: nothing there to run or count.
		if counting then
			table.remove(found)
		end
		if is("function") then
			-- A type function runs while types are checked; its statements are not the program's.
			advance()
			local named = name()
			local was = counting
			counting = false
			functionBody(named.value, named.line)
			counting = was
			return
		end
		name()
		if is("<") then
			skipBalanced()
		end
		expect("=")
		parseType()
	end

	-- Whether `continue` at the current token is the statement, not a variable named so.
	local function isContinue(): boolean
		if not (peek().kind == "name" and peek().value == "continue") then
			return false
		end
		local next = peek(1)
		return not (
			isArguments(1)
			or is(".", 1)
			or is("[", 1)
			or is("=", 1)
			or is(",", 1)
			or is(":", 1)
			or (next.kind == "symbol" and COMPOUND[next.value] ~= nil)
		)
	end

	local function assignmentOrCall()
		suffixed()
		if is("=") or is(",") then
			while is(",") do
				advance()
				suffixed()
			end
			expect("=")
			expressionList()
		elseif peek().kind == "symbol" and COMPOUND[peek().value] then
			advance()
			expression()
		end
	end

	local function statement()
		local token = peek()
		if is("@") then
			-- Attributes belong to the function declaration that follows: one statement.
			attributes()
			statement()
			return
		end
		if counting then
			table.insert(found, { start = token.start, line = token.line })
		end
		local value = token.value
		if token.kind == "name" and value == "export" and is("type", 1) then
			advance()
			advance()
			typeDeclaration()
		elseif token.kind == "name" and value == "type" and (peek(1).kind == "name" or is("function", 1)) then
			advance()
			typeDeclaration()
		elseif isContinue() or value == "break" then
			advance()
		elseif token.kind == "name" or is("(") then
			assignmentOrCall()
		elseif value == "local" then
			advance()
			if is("function") then
				advance()
				local named = name()
				functionBody(named.value, named.line)
			else
				bindings()
				if is("=") then
					advance()
					expressionList()
				end
			end
		elseif value == "function" then
			advance()
			local parts = { name().value }
			while is(".") do
				advance()
				table.insert(parts, "." .. name().value)
			end
			if is(":") then
				advance()
				table.insert(parts, ":" .. name().value)
			end
			functionBody(table.concat(parts), token.line)
		elseif value == "if" then
			blocks += 1
			local id, arms = blocks, 0
			local function arm(implicit: boolean)
				if counting then
					table.insert(
						branches,
						{ line = token.line, block = id, arm = arms, start = peek().start, implicit = implicit }
					)
				end
				arms += 1
			end
			advance()
			expression()
			expect("then")
			arm(false)
			block()
			while is("elseif") do
				advance()
				expression()
				expect("then")
				arm(false)
				block()
			end
			if is("else") then
				advance()
				arm(false)
				block()
			else
				arm(true)
			end
			expect("end")
		elseif value == "while" then
			advance()
			expression()
			expect("do")
			block()
			expect("end")
		elseif value == "do" then
			advance()
			block()
			expect("end")
		elseif value == "for" then
			advance()
			bindings()
			if is("=") then
				advance()
			else
				expect("in")
			end
			expressionList()
			expect("do")
			block()
			expect("end")
		elseif value == "repeat" then
			advance()
			block()
			expect("until")
			expression()
		elseif value == "return" then
			advance()
			local next = peek()
			local ends = next.kind == "eof" or (next.kind == "keyword" and BLOCK_END[next.value]) or is(";")
			if not ends then
				expressionList()
			end
		else
			fail("a statement")
		end
	end

	function block()
		while true do
			while is(";") do
				advance()
			end
			local token = peek()
			if token.kind == "eof" or (token.kind == "keyword" and BLOCK_END[token.value]) then
				return
			end
			statement()
		end
	end

	block()
	if peek().kind ~= "eof" then
		fail("the end of the file")
	end
	return found, functions, branches
end

return statements
