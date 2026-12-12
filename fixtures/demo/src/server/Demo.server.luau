--!strict
-- The demo game's server: a shared counter only the server changes, and a greeting it filters.
-- Small on purpose; it exists so Playthrough's own specs have a real game to drive.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = Instance.new("Folder")
remotes.Name = "DemoRemotes"
local collect = Instance.new("RemoteEvent")
collect.Name = "Collect"
collect.Parent = remotes
remotes.Parent = ReplicatedStorage

-- The total lives on ReplicatedStorage as an attribute, so every client sees the same number.
ReplicatedStorage:SetAttribute("Total", 0)

collect.OnServerEvent:Connect(function(player: Player)
	local coins = (player:GetAttribute("Coins") :: number?) or 0
	player:SetAttribute("Coins", coins + 1)
	ReplicatedStorage:SetAttribute("Total", (ReplicatedStorage:GetAttribute("Total") :: number) + 1)
end)

Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("Coins", 0)
end)
