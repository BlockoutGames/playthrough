--!strict
-- Declaring specs. `Playthrough.spec(options, body)` returns a definition without running
-- anything; a runner calls `definition.collect(definition)` to run the body, which registers
-- tests, hooks and describe blocks through `test`. Requiring a spec module is free of side
-- effects, so the launcher (to read `clients`) and each client (to find its client functions)
-- can require it too. Pure: Lune runs unit specs with this same module.

local Budgets = require("../Assertions/Budgets")
local Conditions = require("./Conditions")
local Each = require("./Each")

local Spec = {}

export type Options = {
	clients: number?, -- players in the session, 0 to 8 (default 1; 0 runs the server alone); ignored by unit specs
	timeout: number?, -- seconds per test and per hook (default 30)
	actionTimeout: number?, -- seconds an action or a locator assertion waits (default 5)
	failOnErrors: boolean?, -- fail a test when the game logs an error during it (default false)
	showChat: boolean?, -- keep Roblox's chat window and bar on screen (default false: hidden)
	recordRemotes: boolean?, -- record remote events for session:remoteEvents (default true)
	trace: boolean?, -- keep a failed test's commands and the screen after each (default false)
	network: (string | Conditions.Custom)?, -- simulated latency, jitter and loss: "3G", or a table
	dataStores: { [string]: { [string]: any } }?, -- saves to start from: store name -> key -> value
	budgets: Budgets.Limits?, -- perf budgets checked on every client through each test (end-to-end)
}

export type TestOptions = { timeout: number?, skip: boolean?, only: boolean?, numberDuplicates: boolean? }

export type Hook = (context: any) -> ()

-- A fixture (test.extend): sets up a value, hands it to the test with `use`, then tears it down.
-- `context` is the test's argument: other fixtures, and the session in an end-to-end spec.
export type Fixture = (use: (value: any) -> (), context: any) -> ()
export type Fixtures = { [string]: Fixture }
-- A test's fixtures in the order they are set up: each extend's after the one it extends, each
-- extend's own by name.
export type FixtureList = { { name: string, fixture: Fixture } }

-- A describe block, or the spec file itself (the root). Hooks apply to every test inside.
export type Scope = {
	name: string?,
	parent: Scope?,
	skip: boolean,
	only: boolean,
	beforeAll: { Hook },
	afterAll: { Hook },
	beforeEach: { Hook },
	afterEach: { Hook },
}

export type TestCase = {
	name: string, -- the full name, describe blocks first: "shop › buying › takes the coins"
	title: string, -- the name given to test()
	options: TestOptions,
	fn: (context: any) -> (),
	scope: Scope,
	line: number?, -- the spec line that declared it, for a test explorer to link to
	fixtures: FixtureList?, -- set for a test of a test.extend: what is set up before it
}

export type Collected = { tests: { TestCase }, root: Scope }

export type Describe = ((name: string, body: () -> ()) -> ()) & {
	skip: (name: string, body: () -> ()) -> (),
	only: (name: string, body: () -> ()) -> (),
}

-- `test`, with the type of what each test and hook receives.
type Registering<Context, Extended> =
	((name: string, fn: (context: Context) -> ()) -> ())
	& ((name: string, options: TestOptions, fn: (context: Context) -> ()) -> ())
	& {
		skip: (name: string, fn: (context: Context) -> ()) -> (),
		only: (name: string, fn: (context: Context) -> ()) -> (),
		beforeAll: (fn: (context: Context) -> ()) -> (),
		afterAll: (fn: (context: Context) -> ()) -> (),
		beforeEach: (fn: (context: Context) -> ()) -> (),
		afterEach: (fn: (context: Context) -> ()) -> (),
		describe: Describe,
		-- One test per row: `test.each({ { 1, "a" }, { 2, "b" } })("maps %s to %s", function(n, s) end)`.
		-- An array row is spread into the arguments; a table row fills `$key` in the name.
		each: (rows: { any }) -> (name: string, fn: (...any) -> ()) -> (),
		-- A test whose tests also get these fixtures, set up before each test.
		extend: (fixtures: Fixtures) -> Extended,
	}

-- A test.extend's tests receive the fixtures beside the context's members, so their argument is
-- untyped.
export type TestFunction = Registering<any, TestFunction>

-- `Playthrough.test` is this with the session's type, so an editor completes
-- `session:client(1):getByTestId(...)` and flags a misspelled method.
export type TestFunctionOf<Context> = Registering<Context, TestFunction>

export type Definition = {
	kind: "PlaythroughSpec",
	options: Options,
	body: () -> (),
	collect: (definition: Definition) -> Collected,
	network: Conditions.Values?, -- the network option, resolved; applied by the launcher
}

-- The separator between describe names and the test's own in a full name.
Spec.SEPARATOR = " › "

local function newScope(name: string?, parent: Scope?): Scope
	return {
		name = name,
		parent = parent,
		skip = false,
		only = false,
		beforeAll = {},
		afterAll = {},
		beforeEach = {},
		afterEach = {},
	}
end

-- What `test` is registering into while a body runs.
type Collecting = { collected: Collected, scope: Scope }
local collecting: Collecting? = nil

local function current(): Collecting
	if not collecting then
		error("test(), describe() and the hooks are called inside a Playthrough.spec body", 3)
	end
	return collecting
end

-- The describe block a body is registering into, for TestEZ's FOCUS() and SKIP().
function Spec.scope(): Scope
	return current().scope
end

-- The scopes from the root down to `scope`.
function Spec.chain(scope: Scope): { Scope }
	local list = {}
	local node: Scope? = scope
	while node do
		table.insert(list, 1, node)
		node = node.parent
	end
	return list
end

-- Runs a spec's body and returns the tests, scopes and hooks it registered.
function Spec.collect(definition: Definition): Collected
	assert(collecting == nil, "a spec body cannot collect another spec")
	local collected: Collected = { tests = {}, root = newScope(nil, nil) }
	collecting = { collected = collected, scope = collected.root }
	local ok, problem: any = pcall(definition.body)
	collecting = nil
	if not ok then
		error(problem, 0)
	end
	return collected
end

-- Drops a collection whose thread was stopped part way (a spec file that hung as it loaded), so
-- the next file can collect.
function Spec.abandon()
	collecting = nil
end

-- Spec.define(options, body), or Spec.define(body) for the defaults.
function Spec.define(options: Options | (() -> ()) | nil, body: (() -> ())?): Definition
	local resolvedBody: (() -> ())? = body
	local resolvedOptions: Options = {}
	if type(options) == "function" then
		resolvedBody = options
	elseif options ~= nil then
		resolvedOptions = options
	end
	assert(type(resolvedBody) == "function", "Playthrough.spec expects (options?, body)")
	local clients = resolvedOptions.clients
	assert(
		clients == nil or (type(clients) == "number" and clients >= 0 and clients <= 8 and clients % 1 == 0),
		"spec option clients must be a whole number from 0 to 8"
	)
	local dataStores = resolvedOptions.dataStores
	if dataStores ~= nil then
		assert(type(dataStores) == "table", "spec option dataStores must be a table of store name = { key = value }")
		for name, entries in dataStores do
			assert(
				type(name) == "string" and type(entries) == "table",
				"spec option dataStores must be a table of store name = { key = value }"
			)
			for key in entries do
				assert(type(key) == "string", `dataStores.{name}: keys are strings, as DataStore keys are`)
			end
		end
	end
	-- Checked here, so a bad value fails the spec as it loads; the launcher applies the result.
	Budgets.validate(resolvedOptions.budgets)
	local network = if resolvedOptions.network ~= nil then Conditions.resolve(resolvedOptions.network) else nil
	-- The definition carries this module's collect, so a runner that loaded a different copy of
	-- the runtime still collects into the copy the spec's `test` registers with.
	return {
		kind = "PlaythroughSpec",
		options = resolvedOptions,
		body = resolvedBody,
		collect = Spec.collect,
		network = network,
	}
end

local function fullName(scope: Scope, title: string): string
	local names = { title }
	local node: Scope? = scope
	while node do
		if node.name then
			table.insert(names, 1, node.name)
		end
		node = node.parent
	end
	return table.concat(names, Spec.SEPARATOR)
end

-- The line in the spec file that called test(): the first frame outside the runtime's own
-- registering modules (this one, Jest's it/test and TestEZ's it). Matched as whole module names, on
-- disk (".../Spec/Jest.luau") and in Roblox ("....Spec.Jest"), so a spec file named Jest.spec.luau
-- is not taken for the module.
local OWN_SOURCE = debug.info(1, "s")
local function isRegistrar(source: string, name: string): boolean
	return string.match(source, `Spec[/\\]{name}%.luau?$`) ~= nil or string.match(source, `Spec%.{name}$`) ~= nil
end
local function declaringLine(): number?
	for level = 3, 12 do
		local source, line = debug.info(level, "sl")
		if source == nil then
			return nil
		end
		local inRuntime = source == OWN_SOURCE
			or source == "[C]"
			or isRegistrar(source, "Jest")
			or isRegistrar(source, "TestEZ")
		if not inRuntime and line and line > 0 then
			return line
		end
	end
	return nil
end

local function register(title: string, options: any, fn: any, fixtures: FixtureList?)
	if type(options) == "function" then
		fn = options
		options = {}
	end
	assert(type(title) == "string" and title ~= "", "test(name, fn): name must be a non-empty string")
	assert(type(fn) == "function", `test({string.format("%q", title)}): missing its function`)
	local state = current()
	local name = fullName(state.scope, title)
	local taken: { [string]: boolean } = {}
	for _, existing in state.collected.tests do
		taken[existing.name] = true
	end
	-- Jest allows two tests of one name (Jest.luau asks for numbering); Playthrough does not,
	-- so a report, --grep and --retries can always tell them apart.
	if taken[name] and options and options.numberDuplicates then
		local count = 2
		while taken[`{name} ({count})`] do
			count += 1
		end
		title = `{title} ({count})`
		name = `{name} ({count})`
	end
	assert(not taken[name], `two tests are named {string.format("%q", name)}`)
	table.insert(state.collected.tests, {
		name = name,
		title = title,
		options = options or {},
		fn = fn,
		scope = state.scope,
		line = declaringLine(),
		fixtures = fixtures,
	})
end

local function group(name: string, body: () -> (), flags: { skip: boolean?, only: boolean? })
	assert(type(name) == "string" and name ~= "", "describe(name, body): name must be a non-empty string")
	assert(type(body) == "function", `describe({string.format("%q", name)}): missing its body`)
	local state = current()
	local parent = state.scope
	local scope = newScope(name, parent)
	scope.skip = flags.skip == true
	scope.only = flags.only == true
	state.scope = scope
	local ok, problem: any = pcall(body)
	state.scope = parent
	if not ok then
		error(problem, 0)
	end
end

type HookKind = "beforeAll" | "afterAll" | "beforeEach" | "afterEach"

local function hook(kind: HookKind): (fn: Hook) -> ()
	return function(fn: Hook)
		assert(type(fn) == "function", `test.{kind}(fn): fn must be a function`)
		local scope = current().scope
		table.insert((scope :: any)[kind], fn)
	end
end

local describe: any = setmetatable({}, {
	__call = function(_, name: string, body: () -> ())
		group(name, body, {})
	end,
})

function describe.skip(name: string, body: () -> ())
	group(name, body, { skip = true })
end

function describe.only(name: string, body: () -> ())
	group(name, body, { only = true })
end

-- test(name, fn), test(name, { timeout = 60 }, fn); test.skip, test.only; the four hooks;
-- test.describe(name, body) with describe.skip and describe.only; test.extend(fixtures), a test
-- whose tests also receive those fixtures.
local function testFunction(fixtures: FixtureList?): TestFunction
	local made: any = setmetatable({}, {
		__call = function(_, name: string, options: any, fn: any)
			register(name, options, fn, fixtures)
		end,
	})
	function made.skip(name: string, fn: (context: any) -> ())
		register(name, { skip = true }, fn, fixtures)
	end
	function made.only(name: string, fn: (context: any) -> ())
		register(name, { only = true }, fn, fixtures)
	end
	function made.each(rows: { any })
		assert(type(rows) == "table", "test.each(rows): rows must be a table")
		return function(template: string, fn: (...any) -> ())
			for index, row in rows do
				local args = Each.argumentsOf(row)
				register(Each.title(template, row, index), { numberDuplicates = true }, function()
					fn(table.unpack(args))
				end, fixtures)
			end
		end
	end
	made.beforeAll = hook("beforeAll")
	made.afterAll = hook("afterAll")
	made.beforeEach = hook("beforeEach")
	made.afterEach = hook("afterEach")
	made.describe = describe
	function made.extend(more: Fixtures): TestFunction
		assert(type(more) == "table", "test.extend(fixtures): fixtures is a table of name = function(use, context)")
		local names = {}
		for name, fixture in more do
			assert(
				type(name) == "string" and type(fixture) == "function",
				"test.extend(fixtures): fixtures is a table of name = function(use, context)"
			)
			table.insert(names, name)
		end
		table.sort(names)
		-- One given again replaces the old, and is set up with the new ones.
		local list: FixtureList = {}
		for _, entry in (fixtures or {}) :: FixtureList do
			if more[entry.name] == nil then
				table.insert(list, entry)
			end
		end
		for _, name in names do
			table.insert(list, { name = name, fixture = more[name] })
		end
		return testFunction(list)
	end
	return made :: TestFunction
end

local test = testFunction(nil)

Spec.test = test

-- Client functions: code a test runs on one client by name. Registered at a spec module's top
-- level, so the server and every client that requires the module know the same names.
local clientFunctions: { [string]: (...any) -> ...any } = {}

export type ClientFunction = { kind: "PlaythroughClientFunction", name: string }

function Spec.clientFunction(name: string, fn: (...any) -> ...any): ClientFunction
	assert(type(name) == "string" and name ~= "", "clientFunction(name, fn): name must be a non-empty string")
	assert(type(fn) == "function", "clientFunction(name, fn): fn must be a function")
	local existing = clientFunctions[name]
	assert(existing == nil or existing == fn, `two client functions are named {string.format("%q", name)}`)
	clientFunctions[name] = fn
	return { kind = "PlaythroughClientFunction", name = name }
end

function Spec.findClientFunction(name: string): ((...any) -> ...any)?
	return clientFunctions[name]
end

return Spec
