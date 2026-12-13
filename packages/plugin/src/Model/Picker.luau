--!strict
-- The locator picker's logic, on a plain description of a GUI tree (no instances, so Lune tests
-- it): the locators that find one element and nothing else, best first, as spec code. It searches
-- as the runtime's client Query does (packages/runtime/src/Client/Query/Query.luau), so a locator
-- unique here is unique when a spec runs it.

local Picker = {}

export type Node = {
	className: string,
	name: string,
	text: string?, -- its own text: ContentText of a label or button, Text of a TextBox
	testId: string?, -- the TestId attribute
	visible: boolean?, -- its own Visible; nil counts as visible
	children: { Node },
}

-- `index` is from 1, as `nth` takes it.
export type Step = {
	kind: "testId" | "role" | "text" | "name" | "filter" | "nth",
	value: string?,
	name: string?,
	exact: boolean?,
	index: number?,
}

export type Candidate = { code: string, reason: string, steps: { Step } }

-- `twin`: an exact variant, worth showing only when the option before it is not unique.
type Option = { steps: { Step }, reason: string, tier: number, twin: boolean? }

-- getByRole's roles and the classes each matches (Query.roles, by IsA).
local ROLES: { [string]: { [string]: boolean } } = {
	button = { TextButton = true, ImageButton = true },
	textbox = { TextBox = true },
	text = { TextLabel = true },
	image = { ImageLabel = true, ImageButton = true },
	list = { ScrollingFrame = true },
	frame = { Frame = true, CanvasGroup = true },
	video = { VideoFrame = true },
	viewport = { ViewportFrame = true },
}
local ROLE_ORDER = { "button", "textbox", "text", "image", "list", "frame", "video", "viewport" }
local TEXT_CLASSES = { TextLabel = true, TextButton = true, TextBox = true }
-- The roles whose text names them, as a player reads a button or a label.
local NAMED = { button = true, text = true, image = true }

-- Values.normalize: whitespace runs become one space, trimmed.
function Picker.normalize(text: string): string
	local collapsed = string.gsub(text, "%s+", " ")
	return string.match(collapsed, "^ ?(.-) ?$") :: string
end

local function matches(text: string, query: string, exact: boolean?): boolean
	local normalized = Picker.normalize(text)
	if exact then
		return normalized == Picker.normalize(query)
	end
	return string.find(string.lower(normalized), string.lower(Picker.normalize(query)), 1, true) ~= nil
end

local function own(node: Node): string
	return node.text or ""
end

local function eachDescendant(node: Node, visit: (Node) -> ())
	for _, child in node.children do
		visit(child)
		eachDescendant(child, visit)
	end
end

-- Query.textOf: its own text and the visible text inside it, in tree order.
function Picker.textOf(node: Node): string
	local parts = {}
	if own(node) ~= "" then
		table.insert(parts, own(node))
	end
	eachDescendant(node, function(descendant)
		if TEXT_CLASSES[descendant.className] and descendant.visible ~= false and own(descendant) ~= "" then
			table.insert(parts, own(descendant))
		end
	end)
	return Picker.normalize(table.concat(parts, " "))
end

local function roleOf(node: Node): string?
	for _, role in ROLE_ORDER do
		if ROLES[role][node.className] then
			return role
		end
	end
	return nil
end

local function apply(scopes: { Node }, step: Step): { Node }
	local found: { Node } = {}
	local seen: { [Node]: boolean } = {}
	local function add(node: Node)
		if not seen[node] then
			seen[node] = true
			table.insert(found, node)
		end
	end
	local function search(keep: (Node) -> boolean)
		for _, scope in scopes do
			eachDescendant(scope, function(node)
				if keep(node) then
					add(node)
				end
			end)
		end
	end
	local kind = step.kind
	if kind == "testId" then
		search(function(node)
			return node.testId == step.value
		end)
	elseif kind == "role" then
		local classes = ROLES[step.value :: string]
		search(function(node)
			return classes[node.className] == true
				and (step.name == nil or matches(Picker.textOf(node), step.name, step.exact))
		end)
	elseif kind == "text" then
		search(function(node)
			return TEXT_CLASSES[node.className] == true and matches(own(node), step.value :: string, step.exact)
		end)
	elseif kind == "name" then
		search(function(node)
			return node.name == step.value
		end)
	elseif kind == "nth" then
		local pick = scopes[step.index :: number]
		if pick then
			add(pick)
		end
	elseif kind == "filter" then
		for _, node in scopes do
			if matches(Picker.textOf(node), step.value :: string) then
				add(node)
			end
		end
	end
	return found
end

-- Every node the steps match, searched from `root` as a locator searches from PlayerGui.
function Picker.resolve(root: Node, steps: { Step }): { Node }
	local current = { root }
	for _, step in steps do
		current = apply(current, step)
	end
	return current
end

-- A Luau string literal for `text`.
function Picker.quote(text: string): string
	local escaped = string.gsub(text, '[%c"\\]', function(char: string): string
		if char == "\n" then
			return "\\n"
		elseif char == "\t" then
			return "\\t"
		elseif char == "\r" then
			return "\\r"
		elseif char == '"' or char == "\\" then
			return "\\" .. char
		end
		return string.format("\\%03d", string.byte(char))
	end)
	return `"{escaped}"`
end

local function stepCode(step: Step): string
	local kind = step.kind
	local value = Picker.quote(step.value or "")
	if kind == "testId" then
		return `getByTestId({value})`
	elseif kind == "role" then
		if step.name then
			local exact = if step.exact then ", exact = true" else ""
			return `getByRole({value}, \{ name = {Picker.quote(step.name)}{exact} })`
		end
		return `getByRole({value})`
	elseif kind == "text" then
		return if step.exact then `getByText({value}, \{ exact = true })` else `getByText({value})`
	elseif kind == "name" then
		return `getByName({value})`
	elseif kind == "filter" then
		return `filter(\{ hasText = {value} })`
	end
	return `nth({step.index})`
end

-- The locator as spec code after the client: `getByTestId("shop"):getByRole("button")`.
function Picker.code(steps: { Step }): string
	local parts = {}
	for _, step in steps do
		table.insert(parts, stepCode(step))
	end
	return table.concat(parts, ":")
end

local function short(text: string): string
	return if #text > 40 then string.sub(text, 1, 37) .. "..." else text
end

local function ordinal(index: number): string
	local tens, ones = index % 100, index % 10
	local suffix = if tens >= 11 and tens <= 13
		then "th"
		elseif ones == 1 then "st"
		elseif ones == 2 then "nd"
		elseif ones == 3 then "rd"
		else "th"
	return `{index}{suffix}`
end

-- The ways to find `node` with one step, best first; whether each is unique depends on the scope.
local function direct(node: Node): { Option }
	local options: { Option } = {}
	local role = roleOf(node)
	-- A TextBox's text is what was typed into it, so it does not name the box.
	local typed = node.className == "TextBox"
	local text = Picker.textOf(node)
	if node.testId then
		table.insert(options, {
			steps = { { kind = "testId", value = node.testId } },
			reason = "its TestId: stays the same when its text or layout change",
			tier = 1,
		})
	end
	-- A container's text is all the text inside it, which names it poorly: filters() covers it.
	if role and NAMED[role] and not typed and text ~= "" then
		table.insert(options, {
			steps = { { kind = "role", value = role, name = text } },
			reason = `the only {role} with "{short(text)}" in its text`,
			tier = 2,
		})
		table.insert(options, {
			steps = { { kind = "role", value = role, name = text, exact = true } },
			reason = `the only {role} whose whole text is "{short(text)}"`,
			tier = 2,
			twin = true,
		})
	end
	if role then
		table.insert(options, { steps = { { kind = "role", value = role } }, reason = `the only {role}`, tier = 2 })
	end
	if TEXT_CLASSES[node.className] and not typed and own(node) ~= "" then
		local ownText = Picker.normalize(own(node))
		table.insert(options, {
			steps = { { kind = "text", value = ownText } },
			reason = `the only text containing "{short(ownText)}"`,
			tier = 3,
		})
		table.insert(options, {
			steps = { { kind = "text", value = ownText, exact = true } },
			reason = `the only text that is exactly "{short(ownText)}"`,
			tier = 3,
			twin = true,
		})
	end
	table.insert(options, {
		steps = { { kind = "name", value = node.name } },
		reason = `the only element named "{short(node.name)}" (breaks if it is renamed)`,
		tier = 4,
	})
	return options
end

-- The step that matches `node` and its kind, for counting with nth.
local function general(node: Node): Step
	local role = roleOf(node)
	return if role then { kind = "role", value = role } else { kind = "name", value = node.name }
end

local function join(a: { Step }, b: { Step }): { Step }
	local steps = table.clone(a)
	table.move(b, 1, #b, #steps + 1, steps)
	return steps
end

local function pathTo(root: Node, target: Node): { Node }?
	if root == target then
		return { root }
	end
	for _, child in root.children do
		local path = pathTo(child, target)
		if path then
			table.insert(path, 1, root)
			return path
		end
	end
	return nil
end

local function isUnique(root: Node, steps: { Step }, target: Node): boolean
	local found = Picker.resolve(root, steps)
	return #found == 1 and found[1] == target
end

-- Its role filtered by a text inside it, outside `target`: the row that says "Sword".
local function filters(node: Node, target: Node): { Option }
	local options: { Option } = {}
	local role = roleOf(node)
	if not role then
		return options
	end
	local function visit(child: Node)
		if #options >= 5 or child == target then
			return
		end
		if TEXT_CLASSES[child.className] and child.className ~= "TextBox" and own(child) ~= "" then
			local text = Picker.normalize(own(child))
			table.insert(options, {
				steps = { { kind = "role", value = role }, { kind = "filter", value = text } },
				reason = `the only {role} containing "{short(text)}"`,
				tier = 4,
			})
		end
		for _, grandchild in child.children do
			visit(grandchild)
		end
	end
	for _, child in node.children do
		visit(child)
	end
	return options
end

-- The options that find `node` alone after `scope`; an exact twin only when the option before
-- it did not.
local function unique(root: Node, scope: { Step }, options: { Option }, node: Node): { Option }
	local found: { Option } = {}
	local previous = false
	for _, option in options do
		if not (option.twin and previous) then
			local steps = join(scope, option.steps)
			previous = isUnique(root, steps, node)
			if previous then
				table.insert(found, { steps = steps, reason = option.reason, tier = option.tier })
			end
		end
	end
	return found
end

-- The ways to find path[index] alone: its own steps, then (up to `depth` parents up) inside the
-- nearest ancestor that is found alone, by a step or by its place among the matches there.
-- `all` keeps looking inside a parent when its own steps already work.
local function locate(root: Node, path: { Node }, index: number, target: Node, depth: number, all: boolean): { Option }
	local node = path[index]
	local options = direct(node)
	for _, option in filters(node, target) do
		table.insert(options, option)
	end
	local found = unique(root, {}, options, node)
	local alone = #found
	if depth == 0 or (alone > 0 and not all) then
		return found
	end
	-- Inside a parent, only the steps that do not already find it alone (nor their exact twins).
	local codes: { [string]: boolean } = {}
	for _, option in found do
		codes[Picker.code(option.steps)] = true
	end
	local rest: { Option } = {}
	local skipTwin = false
	for _, option in options do
		if codes[Picker.code(option.steps)] then
			skipTwin = true
		elseif not (option.twin and skipTwin) then
			skipTwin = false
			table.insert(rest, option)
		end
	end
	local everywhere = #Picker.resolve(root, { general(node) })
	for ancestor = index - 1, 2, -1 do
		local parents = locate(root, path, ancestor, target, depth - 1, false)
		for _, parent in parents do
			local parentCode = Picker.code(parent.steps)
			local inside = unique(root, parent.steps, rest, node)
			for _, option in inside do
				option.reason = `unique inside {parentCode}`
				option.tier = 5
				table.insert(found, option)
			end
			if #inside == 0 and alone == 0 then
				local base = join(parent.steps, { general(node) })
				local inParent = Picker.resolve(root, base)
				local position = table.find(inParent, node)
				-- A parent that holds every match narrows nothing: counting on the screen reads better.
				if position and #inParent < everywhere then
					table.insert(found, {
						steps = join(base, { { kind = "nth", index = position } }),
						reason = `the {ordinal(position)} match inside {parentCode} (breaks if the order changes)`,
						tier = 6,
					})
				end
			end
		end
		if #parents > 0 then
			break
		end
	end
	return found
end

-- The locators that find `target` and nothing else under `root` (a PlayerGui or StarterGui),
-- best first: its TestId, its role and text, its text, its name, then inside a parent found
-- alone, and last its place in order on the screen. At most `limit` (3).
function Picker.candidates(root: Node, target: Node, limit: number?): { Candidate }
	local path = pathTo(root, target)
	if not path or target == root then
		return {}
	end
	local found = locate(root, path, #path, target, 2, true)
	if #found == 0 then
		local base = { general(target) }
		local position = table.find(Picker.resolve(root, base), target)
		if position then
			table.insert(found, {
				steps = join(base, { { kind = "nth", index = position } }),
				reason = `the {ordinal(position)} match on the screen (breaks if the order changes)`,
				tier = 7,
			})
		end
	end
	local ranked = {}
	for order, option in found do
		table.insert(ranked, { option = option, order = order })
	end
	table.sort(ranked, function(a, b)
		return if a.option.tier ~= b.option.tier then a.option.tier < b.option.tier else a.order < b.order
	end)
	local best: { Candidate } = {}
	local seen: { [string]: boolean } = {}
	for _, entry in ranked do
		local code = Picker.code(entry.option.steps)
		if not seen[code] and #best < (limit or 3) then
			seen[code] = true
			table.insert(best, { code = code, reason = entry.option.reason, steps = entry.option.steps })
		end
	end
	return best
end

return Picker
