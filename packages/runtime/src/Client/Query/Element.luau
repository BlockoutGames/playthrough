--!strict
-- Client side: what one GUI element says about itself (its own text, whether it takes input, its
-- path). Pure, given the element: no services, so Lune specs build an Instance tree and test the
-- modules that use it (Snapshot, Accessibility).

local Element = {}

-- An element's own text as a player reads it: ContentText strips rich-text tags.
function Element.ownText(instance: Instance): string
	if instance:IsA("TextBox") then
		return instance.Text
	elseif instance:IsA("TextLabel") or instance:IsA("TextButton") then
		return instance.ContentText
	end
	return ""
end

function Element.isText(instance: Instance): boolean
	return instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")
end

function Element.interactable(instance: Instance): boolean
	local ok, value = pcall(function()
		return (instance :: any).Interactable
	end)
	return not ok or value ~= false
end

-- Whether an element takes input: no Interactable = false on it or above it, no Disabled
-- attribute, and for a TextBox, TextEditable.
function Element.enabled(instance: Instance): boolean
	if instance:GetAttribute("Disabled") == true then
		return false
	end
	if instance:IsA("TextBox") and not instance.TextEditable then
		return false
	end
	local node: Instance? = instance
	while node and node:IsA("GuiObject") do
		if not Element.interactable(node) then
			return false
		end
		node = node.Parent
	end
	return true
end

-- Its names from the ScreenGui (or other LayerCollector) down: "Shop > Window > Buy".
function Element.path(instance: Instance): string
	local names = {}
	local node: Instance? = instance
	while node and not node:IsA("PlayerGui") and not node:IsA("DataModel") do
		table.insert(names, 1, node.Name)
		if node:IsA("LayerCollector") then
			break
		end
		node = node.Parent
	end
	return table.concat(names, " > ")
end

return Element
