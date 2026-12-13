--!strict
-- The demo game's server: a shared counter only the server changes, a message back to the player
-- who collected, a remote function that answers a player's coin count, coins saved per player,
-- and a kiosk prompt and a button in the world.
-- Small on purpose; it exists so Playthrough's own specs have a real game to drive.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = Instance.new("Folder")
remotes.Name = "DemoRemotes"
local collect = Instance.new("RemoteEvent")
collect.Name = "Collect"
collect.Parent = remotes
local collected = Instance.new("RemoteEvent")
collected.Name = "Collected"
collected.Parent = remotes
local donate = Instance.new("RemoteEvent")
donate.Name = "Donate"
donate.Parent = remotes
local getCoins = Instance.new("RemoteFunction")
getCoins.Name = "GetCoins"
getCoins.Parent = remotes
remotes.Parent = ReplicatedStorage

-- Saves: Playthrough's in-memory stores in a test build (seeded by a spec's dataStores option),
-- Roblox's DataStoreService live.
local testing = ReplicatedStorage:FindFirstChild("Playthrough")
local DataStoreService = if testing
	then require(testing:WaitForChild("DataStores")) :: any
	else game:GetService("DataStoreService")
local saves = DataStoreService:GetDataStore("PlayerData")

local function saveKey(player: Player): string
	return `Player_{player.UserId}`
end

getCoins.OnServerInvoke = function(player: Player): number
	return (player:GetAttribute("Coins") :: number?) or 0
end

-- The total lives on ReplicatedStorage as an attribute, so every client sees the same number.
ReplicatedStorage:SetAttribute("Total", 0)

collect.OnServerEvent:Connect(function(player: Player)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	player:SetAttribute("Coins", coins + 1)
	saves:SetAsync(saveKey(player), { coins = coins + 1 })
	ReplicatedStorage:SetAttribute("Total", (ReplicatedStorage:GetAttribute("Total") :: number) + 1)
	collected:FireClient(player, coins + 1)
end)

-- Donate checks everything a modified client could send: client:fuzzServer finds nothing here.
donate.OnServerEvent:Connect(function(player: Player, amount: unknown)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	if type(amount) ~= "number" or amount ~= amount or amount % 1 ~= 0 or amount < 1 or amount > coins then
		return
	end
	player:SetAttribute("Coins", coins - amount)
	ReplicatedStorage:SetAttribute("Total", (ReplicatedStorage:GetAttribute("Total") :: number) + amount)
end)

Players.PlayerAdded:Connect(function(player)
	local save = saves:GetAsync(saveKey(player))
	player:SetAttribute("Coins", if save then save.coins else 0)
end)

-- The world: a kiosk opened with its prompt, and a button pressed with a click.
local kiosk = workspace:WaitForChild("Kiosk")
local prompt = kiosk:WaitForChild("Prompt") :: ProximityPrompt
prompt.Triggered:Connect(function(player: Player)
	player:SetAttribute("Opened", true)
end)
local detector = workspace:WaitForChild("Button"):WaitForChild("Detector") :: ClickDetector
detector.MouseClick:Connect(function(player: Player)
	player:SetAttribute("Pressed", ((player:GetAttribute("Pressed") :: number?) or 0) + 1)
end)
