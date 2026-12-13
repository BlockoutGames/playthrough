--!strict
-- Client side: the 3D world. Walks the player's character to a place, triggers a ProximityPrompt
-- as holding its key does, and clicks a part (a ClickDetector) where it shows on screen, with real
-- input. Each refuses with the reason a player could not do it either: too far, not on screen,
-- behind something.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Input = require("./Input")

local World = {}

local REACHED = 2 -- studs on the ground plane that count as arrived
local REISSUE = 1 -- seconds between MoveTo calls: Roblox drops a MoveTo after 8 seconds
local CHARACTER_TIMEOUT = 10
-- Seconds a held prompt has to fire Triggered: one second was not always enough on a busy machine.
local TRIGGER_WAIT = 5

local function character(): (Model, Humanoid)
	local player = Players.LocalPlayer
	local model = player.Character or player.CharacterAdded:Wait()
	local humanoid = model:WaitForChild("Humanoid", CHARACTER_TIMEOUT) :: Humanoid?
	if humanoid == nil or humanoid.Health <= 0 then
		error("the player has no living character", 0)
	end
	return model, humanoid
end

local function name(instance: Instance): string
	return instance:GetFullName()
end

local function flat(point: Vector3): Vector3
	return Vector3.new(point.X, 0, point.Z)
end

-- How far `point` is from a box, on the ground plane: 0 inside it.
local function boxDistance(cframe: CFrame, size: Vector3, point: Vector3): number
	local inBox = cframe:PointToObjectSpace(point)
	local half = size / 2
	local nearest = cframe:PointToWorldSpace(
		Vector3.new(
			math.clamp(inBox.X, -half.X, half.X),
			math.clamp(inBox.Y, -half.Y, half.Y),
			math.clamp(inBox.Z, -half.Z, half.Z)
		)
	)
	return (flat(point) - flat(nearest)).Magnitude
end

-- Where to walk to, and how far a point is from arriving: from a point, its distance; from a part
-- or a model, its distance to their box, since a solid part stops a character at its side.
local function goalOf(target: any): (Vector3, (Vector3) -> number)
	if typeof(target) == "Instance" and target:IsA("Attachment") then
		target = target.WorldPosition
	end
	if typeof(target) == "Vector3" then
		local point: Vector3 = target
		return point, function(from)
			return (flat(from) - flat(point)).Magnitude
		end
	elseif typeof(target) == "Instance" and target:IsA("BasePart") then
		local part: BasePart = target
		return part.Position, function(from)
			return boxDistance(part.CFrame, part.Size, from)
		end
	elseif typeof(target) == "Instance" and target:IsA("Model") then
		local model: Model = target
		return model:GetPivot().Position,
			function(from)
				local cframe, size = model:GetBoundingBox()
				return boxDistance(cframe, size, from)
			end
	end
	error(`expected a Vector3, a part, a model or an attachment; got {typeof(target)}`, 0)
end

-- Walks the character to `target` and returns how far from it (on the ground plane) it stopped.
function World.moveTo(target: any, timeout: number): number
	local model, humanoid = character()
	local goal, away = goalOf(target)
	local function distance(): number
		return away(model:GetPivot().Position)
	end
	local deadline = os.clock() + timeout
	while distance() > REACHED and os.clock() < deadline do
		humanoid:MoveTo(goal)
		local issued = os.clock()
		while distance() > REACHED and os.clock() < math.min(deadline, issued + REISSUE) do
			Input.frame()
		end
	end
	local left = distance()
	humanoid:MoveTo(model:GetPivot().Position) -- stop here rather than keep walking
	if left > REACHED then
		error(
			`could not reach {if typeof(target) == "Instance" then target:GetFullName() else goal}: stopped {string.format(
				"%.1f",
				left
			)} studs away after {timeout}s`,
			0
		)
	end
	return left
end

-- The prompt's position, as Roblox measures its activation distance.
local function promptPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent == nil then
		return nil
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

-- Waits until the prompt can be used from where the character stands, holds it for its
-- HoldDuration, and waits for it to trigger.
function World.triggerPrompt(prompt: ProximityPrompt, timeout: number)
	if typeof(prompt) ~= "Instance" or not prompt:IsA("ProximityPrompt") then
		error(`triggerPrompt takes a ProximityPrompt; got {typeof(prompt)}`, 0)
	end
	local model = character()
	local deadline = os.clock() + timeout
	local problem = ""
	while true do
		local where = promptPosition(prompt)
		if not ProximityPromptService.Enabled then
			problem = "ProximityPromptService is disabled"
		elseif not prompt.Enabled then
			problem = `{name(prompt)} is not enabled`
		elseif where == nil then
			problem = `{name(prompt)} is not in a part, a model or an attachment`
		else
			local away = (model:GetPivot().Position - where).Magnitude
			if away > prompt.MaxActivationDistance then
				problem =
					`{name(prompt)} is {string.format("%.1f", away)} studs away; its MaxActivationDistance is {prompt.MaxActivationDistance} (moveTo it first)`
			else
				break
			end
		end
		if os.clock() >= deadline then
			error(problem, 0)
		end
		Input.frame()
	end

	local triggered = false
	local connection = prompt.Triggered:Connect(function()
		triggered = true
	end)
	-- A hold only counts once Roblox shows the prompt, which can be a moment after the character
	-- is in range: hold again each second until it triggers.
	local waitUntil = os.clock() + TRIGGER_WAIT
	repeat
		prompt:InputHoldBegin()
		local holdUntil = os.clock() + prompt.HoldDuration
		while os.clock() < holdUntil do
			Input.frame()
		end
		prompt:InputHoldEnd()
		local retryAt = os.clock() + 1
		while not triggered and os.clock() < math.min(retryAt, waitUntil) do
			Input.frame()
		end
	until triggered or os.clock() >= waitUntil
	connection:Disconnect()
	if not triggered then
		error(
			`{name(prompt)} did not trigger: another prompt may be shown in its place (Exclusivity), or it needs line of sight`,
			0
		)
	end
end

-- Clicks the middle of a part where the camera shows it, as a player's mouse would.
function World.clickPart(part: BasePart, button: string?)
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		error(`clickPart takes a part; got {typeof(part)}`, 0)
	end
	local camera = workspace.CurrentCamera
	local point, inView = camera:WorldToScreenPoint(part.Position)
	local size = camera.ViewportSize - GuiService:GetGuiInset()
	if not inView or point.X < 0 or point.Y < 0 or point.X > size.X or point.Y > size.Y then
		error(`{name(part)} is not on screen; turn the camera or move the character so it shows`, 0)
	end
	local origin = camera.CFrame.Position
	local parameters = RaycastParams.new()
	parameters.FilterType = Enum.RaycastFilterType.Exclude
	parameters.FilterDescendantsInstances = { (character()) }
	local hit = workspace:Raycast(origin, (part.Position - origin) * 1.01, parameters)
	if hit and hit.Instance ~= part and not hit.Instance:IsDescendantOf(part) then
		error(`{name(part)} is behind {name(hit.Instance)}`, 0)
	end
	Input.click(Vector2.new(point.X, point.Y), button, 1)
end

return World
