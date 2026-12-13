--!strict
-- Client side: a text outline of what the player can see, for failure messages and for anyone
-- (or any agent) writing a locator. Only shown elements; only the ones that carry meaning (text,
-- buttons, text boxes, images, test ids); containers without meaning are flattened.
--
-- - ScreenGui Shop
--   - TextLabel "Coins: 120"
--   - TextButton "Buy" #BuyButton [TestId=shop.buy]
--
-- `outline(element, true)` is the stable form toMatchScreenSnapshot keeps: siblings sorted, ids
-- masked. Pure but for `capture`, which reads the local player's PlayerGui.

local Element = require("./Element")
local Protocol = require("../../Shared/Protocol")
local Values = require("../../Shared/Assertions/Values")

local Snapshot = {}

local MAX_LINES = 300

local function label(instance: GuiObject): string?
	local parts = { instance.ClassName }
	local text = ""
	if instance:IsA("TextBox") then
		text = instance.Text
		if text == "" and instance.PlaceholderText ~= "" then
			table.insert(parts, `placeholder={string.format("%q", instance.PlaceholderText)}`)
		end
	elseif instance:IsA("TextLabel") or instance:IsA("TextButton") then
		text = instance.ContentText
	end
	text = Values.normalize(text)
	if text ~= "" then
		table.insert(parts, string.format("%q", string.sub(text, 1, 80)))
	end
	local testId = instance:GetAttribute(Protocol.TEST_ID)
	local meaningful = text ~= ""
		or testId ~= nil
		or instance:IsA("GuiButton")
		or instance:IsA("TextBox")
		or ((instance:IsA("ImageLabel") or instance:IsA("ImageButton")) and instance.Image ~= "")
	if not meaningful then
		return nil
	end
	table.insert(parts, `#{instance.Name}`)
	if testId ~= nil then
		table.insert(parts, `[TestId={tostring(testId)}]`)
	end
	if not Element.enabled(instance) then
		table.insert(parts, "(disabled)")
	end
	return table.concat(parts, " ")
end

-- Child order is creation order, which can change from run to run; LayoutOrder, then name,
-- class and text, is the same every time and follows lists' order on screen.
local function sorted(children: { Instance }): { Instance }
	local function order(instance: Instance): number
		return if instance:IsA("GuiObject") then instance.LayoutOrder else 0
	end
	table.sort(children, function(a, b)
		if order(a) ~= order(b) then
			return order(a) < order(b)
		end
		local keyA = `{a.Name}\0{a.ClassName}\0{Element.ownText(a)}`
		local keyB = `{b.Name}\0{b.ClassName}\0{Element.ownText(b)}`
		return keyA < keyB
	end)
	return children
end

local GUID = "{?%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x}?"

-- The outline of `roots` (each and what is inside it), or "(nothing on screen)".
local function render(roots: { Instance }, stable: boolean): string
	local lines = {}
	local truncated = false
	local function line(depth: number, text: string)
		if #lines >= MAX_LINES then
			truncated = true
			return
		end
		-- GenerateGUID names and texts differ every run.
		text = if stable then (string.gsub(text, GUID, "<guid>")) else text
		table.insert(lines, `{string.rep("  ", depth)}- {text}`)
	end
	local walk: (Instance, number) -> ()
	local function visit(child: Instance, depth: number)
		if child:IsA("LayerCollector") then
			if child.Enabled then
				line(depth, `{child.ClassName} {child.Name}`)
				walk(child, depth + 1)
			end
		elseif child:IsA("GuiObject") then
			if child.Visible then
				local text = label(child)
				if text then
					line(depth, text)
					walk(child, depth + 1)
				else
					walk(child, depth)
				end
			end
		elseif child:IsA("Folder") then
			walk(child, depth)
		end
	end
	function walk(instance: Instance, depth: number)
		local children = instance:GetChildren()
		if stable then
			sorted(children)
		end
		for _, child in children do
			visit(child, depth)
		end
	end
	for _, root in roots do
		visit(root, 0)
	end
	if truncated then
		table.insert(lines, `... (cut at {MAX_LINES} lines)`)
	end
	return if #lines == 0 then "(nothing on screen)" else table.concat(lines, "\n")
end

-- One element and what is inside it; `stable` sorts siblings and masks GUIDs.
function Snapshot.outline(root: Instance, stable: boolean?): string
	return render({ root }, stable == true)
end

-- The whole screen of the local player.
function Snapshot.capture(): string
	local player = game:GetService("Players").LocalPlayer
	local gui = player:FindFirstChildOfClass("PlayerGui")
	return render(if gui then gui:GetChildren() else {}, false)
end

return Snapshot
