--!strict
-- client:fuzzServer: the arguments a modified client sends a RemoteEvent to break the server.
-- Each case is one fire: a valid call with one argument swapped for a hostile value, or, with no
-- valid call given, each hostile value alone. The list is fixed, so a finding repeats every run.

local Fuzz = {}

export type Value = { label: string, value: any }
export type Case = { label: string, args: { [number]: any, n: number } }

local LONG = 50000

-- Values a server must not trust: wrong types, numbers at the edges, NaN, huge strings, odd
-- tables, and `instances` (other players and their characters) a client should not name.
function Fuzz.values(instances: { Instance }?): { Value }
	local deep: any = {}
	local inner = deep
	for _ = 1, 40 do
		inner.next = {}
		inner = inner.next
	end
	local list: { Value } = {
		{ label = "nil", value = nil },
		{ label = "true", value = true },
		{ label = "false", value = false },
		{ label = "0", value = 0 },
		{ label = "-1", value = -1 },
		{ label = "0.5", value = 0.5 },
		{ label = "-1e9", value = -1e9 },
		{ label = "2^53", value = 2 ^ 53 },
		{ label = "1e308", value = 1e308 },
		{ label = "math.huge", value = math.huge },
		{ label = "-math.huge", value = -math.huge },
		{ label = "NaN", value = 0 / 0 },
		{ label = '""', value = "" },
		{ label = `a {LONG}-character string`, value = string.rep("A", LONG) },
		{ label = '"\\0"', value = "\0" },
		{ label = '"../"', value = "../" },
		{ label = "{}", value = {} },
		{ label = "{ 1, 2, 3 }", value = { 1, 2, 3 } },
		{ label = '{ key = "value" }', value = { key = "value" } },
		{ label = "a table 40 deep", value = deep },
	}
	if typeof(Vector3) == "table" then
		table.insert(list, { label = "Vector3 of NaN", value = Vector3.new(0 / 0, 0 / 0, 0 / 0) })
		table.insert(list, { label = "Vector3 of 1e9", value = Vector3.new(1e9, 1e9, 1e9) })
	end
	local named: { Instance } = instances or {}
	for _, instance in named do
		table.insert(list, { label = instance:GetFullName(), value = instance })
	end
	return list
end

local function packed(list: { any }, n: number): { [number]: any, n: number }
	local result: any = table.move(list, 1, n, 1, {})
	result.n = n
	return result
end

-- The fires to make. `valid` is a call the interface sends (`{ "sword", 1 }`): each of its
-- arguments in turn takes each hostile value. (No fire adds an argument: a server that ignores
-- extras would act on the valid call, which is no finding.)
function Fuzz.cases(valid: { any }?, values: { Value }): { Case }
	local cases: { Case } = { { label = "no arguments", args = packed({}, 0) } }
	local n = if valid then (valid :: any).n or #valid else 0
	if n == 0 then
		for _, hostile in values do
			table.insert(cases, { label = hostile.label, args = packed({ hostile.value }, 1) })
		end
		return cases
	end
	local base = valid :: { any }
	for index = 1, n do
		for _, hostile in values do
			local args = packed(base, n)
			args[index] = hostile.value
			table.insert(cases, { label = `argument {index} = {hostile.label}`, args = args })
		end
	end
	return cases
end

-- What a player owns that a fire must not change, as one comparable line: their leaderstats'
-- values and their attributes.
function Fuzz.holdings(player: Instance): string
	local parts: { string } = {}
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		for _, value in stats:GetDescendants() do
			if value:IsA("ValueBase") then
				table.insert(parts, `{value.Name} = {tostring((value :: any).Value)}`)
			end
		end
	end
	for name, value in player:GetAttributes() do
		table.insert(parts, `{name} = {tostring(value)}`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

return Fuzz
