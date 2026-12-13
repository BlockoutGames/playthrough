--!strict
-- Client side: a text outline of what the player can see, for failure messages and for anyone
-- (or any agent) writing a locator. Only shown elements; only the ones that carry meaning (text,
-- buttons, text boxes, images, test ids); containers without meaning are flattened.
--
-- - ScreenGui Shop
--   - TextLabel "Coins: 120"
--   - TextButton "Buy" #BuyButton [TestId=shop.buy]

local Players = game:GetService("Players")
local Query = require("./Query")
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
	if not Query.enabled(instance) then
		table.insert(parts, "(disabled)")
	end
	return table.concat(parts, " ")
end

function Snapshot.capture(): string
	local lines = {}
	local truncated = false
	local function line(depth: number, text: string)
		if #lines >= MAX_LINES then
			truncated = true
			return
		end
		table.insert(lines, `{string.rep("  ", depth)}- {text}`)
	end
	local function walk(instance: Instance, depth: number)
		for _, child in instance:GetChildren() do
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
	end
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if gui then
		walk(gui, 0)
	end
	if truncated then
		table.insert(lines, `... (cut at {MAX_LINES} lines)`)
	end
	return if #lines == 0 then "(nothing on screen)" else table.concat(lines, "\n")
end

return Snapshot
