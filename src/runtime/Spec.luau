--!strict
-- The spec registry: `Playthrough.spec(options, body)` returns a spec without running it, and the
-- server runner calls `collect` to run the body, which registers the tests through `test`.
-- Requiring a spec module is free of side effects, so the launcher (to read `clients`) and each
-- client (to find its client functions) can require it too.

local Spec = {}

export type Options = {
	clients: number?, -- players in the session, 1 to 8 (default 1)
	timeout: number?, -- seconds per test (default 30)
	actionTimeout: number?, -- seconds an action or a locator assertion waits (default 5)
	failOnErrors: boolean?, -- fail a test when the game logs an error during it (default false)
	showChat: boolean?, -- keep Roblox's chat window and bar on screen (default false: hidden)
}

export type TestOptions = { timeout: number?, skip: boolean?, only: boolean? }

export type TestCase = {
	name: string,
	options: TestOptions,
	fn: (session: any) -> (),
}

export type Hooks = {
	beforeAll: { (session: any) -> () },
	afterAll: { (session: any) -> () },
	beforeEach: { (session: any) -> () },
	afterEach: { (session: any) -> () },
}

export type Definition = {
	kind: "PlaythroughSpec",
	options: Options,
	body: () -> (),
}

export type Collected = { tests: { TestCase }, hooks: Hooks }

local collecting: Collected? = nil

local function current(): Collected
	if not collecting then
		error("test() and the hooks are called inside a Playthrough.spec body", 3)
	end
	return collecting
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
		clients == nil or (type(clients) == "number" and clients >= 1 and clients <= 8 and clients % 1 == 0),
		"spec option clients must be a whole number from 1 to 8"
	)
	return { kind = "PlaythroughSpec", options = resolvedOptions, body = resolvedBody }
end

-- Runs a spec's body and returns the tests and hooks it registered.
function Spec.collect(definition: Definition): Collected
	local collected: Collected =
		{ tests = {}, hooks = { beforeAll = {}, afterAll = {}, beforeEach = {}, afterEach = {} } }
	collecting = collected
	local ok, problem: any = pcall(definition.body)
	collecting = nil
	if not ok then
		error(problem, 0)
	end
	return collected
end

local function register(name: string, options: any, fn: any)
	if type(options) == "function" then
		fn = options
		options = {}
	end
	assert(type(name) == "string" and name ~= "", "test(name, fn): name must be a non-empty string")
	assert(type(fn) == "function", `test({string.format("%q", name)}): missing its function`)
	local list = current().tests
	for _, existing in list do
		assert(existing.name ~= name, `two tests are named {string.format("%q", name)}`)
	end
	table.insert(list, { name = name, options = options or {}, fn = fn })
end

local test = setmetatable({}, {
	__call = function(_, name: string, options: any, fn: any)
		register(name, options, fn)
	end,
})

function test.skip(name: string, fn: (session: any) -> ())
	register(name, { skip = true }, fn)
end

function test.only(name: string, fn: (session: any) -> ())
	register(name, { only = true }, fn)
end

function test.beforeAll(fn: (session: any) -> ())
	table.insert(current().hooks.beforeAll, fn)
end

function test.afterAll(fn: (session: any) -> ())
	table.insert(current().hooks.afterAll, fn)
end

function test.beforeEach(fn: (session: any) -> ())
	table.insert(current().hooks.beforeEach, fn)
end

function test.afterEach(fn: (session: any) -> ())
	table.insert(current().hooks.afterEach, fn)
end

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
