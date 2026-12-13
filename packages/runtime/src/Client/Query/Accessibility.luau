--!strict
-- Client side: what expect(locator).toBeAccessible() checks in an element and everything shown
-- inside it. Text contrast against what is behind it (WCAG's ratio), text too small to read, text
-- cut off, and buttons too small to tap. Each issue is one line with the element's path. Hidden
-- elements (Visible = false, a disabled ScreenGui, no size, fully transparent text) are skipped.
-- Pure, given the element: Lune specs build the tree.

local Element = require("./Element")

local Accessibility = {}

export type Options = {
	contrast: number?, -- the least ratio for normal text (default 4.5, WCAG AA); 0 turns it off
	largeContrast: number?, -- for large text: 24 px, or 19 px bold (default 3)
	minTextSize: number?, -- the least text size in pixels (default 12); 0 turns it off
	minTouchTarget: number?, -- the least width and height of a button in pixels (default 44)
}

type RGB = { r: number, g: number, b: number }

local function rgb(color: Color3): RGB
	return { r = color.R, g = color.G, b = color.B }
end

-- `top` drawn over `bottom` with `alpha` opacity.
local function blend(bottom: RGB, top: RGB, alpha: number): RGB
	return {
		r = bottom.r + (top.r - bottom.r) * alpha,
		g = bottom.g + (top.g - bottom.g) * alpha,
		b = bottom.b + (top.b - bottom.b) * alpha,
	}
end

local function hex(color: RGB): string
	return string.format(
		"#%02X%02X%02X",
		math.round(color.r * 255),
		math.round(color.g * 255),
		math.round(color.b * 255)
	)
end

-- WCAG 2's relative luminance and contrast ratio.
local function luminance(color: RGB): number
	local function channel(value: number): number
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
end

function Accessibility.contrast(a: RGB, b: RGB): number
	local light, dark = luminance(a), luminance(b)
	if dark > light then
		light, dark = dark, light
	end
	return (light + 0.05) / (dark + 0.05)
end

-- The colour behind an element's text: its own background and those of its ancestors, blended
-- down to the nearest opaque one. Nil when that is not known: an image, or nothing opaque before
-- the ScreenGui (the 3D world shows through).
local function background(instance: Instance): RGB?
	local layers: { { color: RGB, alpha: number } } = {}
	local node: Instance? = instance
	while node and node:IsA("GuiObject") do
		if (node:IsA("ImageLabel") or node:IsA("ImageButton")) and node.Image ~= "" and node.ImageTransparency < 1 then
			return nil
		end
		local alpha = 1 - node.BackgroundTransparency
		if alpha > 0 then
			table.insert(layers, { color = rgb(node.BackgroundColor3), alpha = alpha })
			if alpha >= 1 then
				local color = layers[#layers].color
				for index = #layers - 1, 1, -1 do
					color = blend(color, layers[index].color, layers[index].alpha)
				end
				return color
			end
		end
		node = node.Parent
	end
	return nil
end

-- The size text shows at: TextSize, or for TextScaled the height the engine fitted it to.
local function textSize(instance: TextLabel): (number, boolean)
	if instance.TextScaled then
		local _, breaks = string.gsub(instance.ContentText, "\n", "")
		-- shortcut: wrapped lines count as one, so wrapped scaled text can read larger than it is.
		return instance.TextBounds.Y / (breaks + 1) / instance.LineHeight, true
	end
	return instance.TextSize, false
end

local function bold(instance: TextLabel): boolean
	return instance.FontFace.Weight.Value >= Enum.FontWeight.Bold.Value
end

local function round(value: number): string
	return (string.gsub(string.format("%.1f", value), "%.0$", ""))
end

local function checkText(instance: TextLabel, options: Options, add: (string) -> ())
	if Element.ownText(instance) == "" or instance.TextTransparency >= 1 then
		return
	end
	local size, scaled = textSize(instance)
	local minimum = options.minTextSize or 12
	if size < minimum then
		add(`text size {round(size)} px{if scaled then " (TextScaled)" else ""} is under {minimum} px`)
	end
	local behind = background(instance)
	if behind then
		local large = size >= 24 or (size >= 19 and bold(instance))
		local needed = if large then options.largeContrast or 3 else options.contrast or 4.5
		local text = blend(behind, rgb(instance.TextColor3), 1 - instance.TextTransparency)
		local ratio = Accessibility.contrast(text, behind)
		if ratio < needed then
			add(
				`text contrast {string.format("%.2f", ratio)}:1 is under {needed}:1 ({hex(text)} on {hex(behind)}{if large
					then ", large text"
					else ""})`
			)
		end
	end
	if not instance.TextFits then
		add(
			if instance.TextTruncate ~= Enum.TextTruncate.None
				then `text is cut off (TextTruncate = {instance.TextTruncate.Name})`
				else "text does not fit its box (TextFits = false)"
		)
	end
end

-- Every issue in `root` and what is shown inside it, as "Shop > Buy: what is wrong".
function Accessibility.check(root: Instance, options: Options?): { string }
	local given: Options = options or {}
	local issues = {}
	local function visit(instance: Instance)
		if instance:IsA("LayerCollector") then
			if not instance.Enabled then
				return
			end
		elseif instance:IsA("GuiObject") then
			if not instance.Visible then
				return
			end
			local size = instance.AbsoluteSize
			if size.X > 0 and size.Y > 0 then
				local function add(problem: string)
					table.insert(issues, `{Element.path(instance)}: {problem}`)
				end
				if Element.isText(instance) then
					checkText(instance :: TextLabel, given, add)
				end
				local target = given.minTouchTarget or 44
				if instance:IsA("GuiButton") and (size.X < target or size.Y < target) then
					add(`touch target {round(size.X)}x{round(size.Y)} px is under {target}x{target} px`)
				end
			end
		elseif not instance:IsA("Folder") then
			return
		end
		for _, child in instance:GetChildren() do
			visit(child)
		end
	end
	visit(root)
	return issues
end

return Accessibility
