--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Network = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Network"))

local NetworkAudience = {}
local readyPlayers: { Player } = {}

function NetworkAudience.GetPlayers(): { Player }
	return readyPlayers
end

function NetworkAudience.IsReady(player: Player): boolean
	return table.find(readyPlayers, player) ~= nil
end

function NetworkAudience.Init(sendInitialState: (Player) -> ())
	Network.ClientReady.listen(function(_, player: Player)
		if player.Parent ~= Players or player:GetAttribute("DataLoaded") ~= true or NetworkAudience.IsReady(player) then
			return
		end
		table.insert(readyPlayers, player)
		sendInitialState(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local index = table.find(readyPlayers, player)
		if index then
			table.remove(readyPlayers, index)
		end
	end)

	ReplicatedStorage:SetAttribute("IngameNetworkReady", true)
end

return NetworkAudience
