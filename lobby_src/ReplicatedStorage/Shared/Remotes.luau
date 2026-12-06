--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

local REMOTE_NAMES = {
	"RollClass",
	"BuyOrEquipClass",
	"QuickPlayTeleport",
	"PodAction",
	"ClassRolled",
	"LobbyNotify",
	"QueueStateUpdated",
	"PodsSnapshot",
}

local function getFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild("LobbyRemotes")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "LobbyRemotes"
	folder.Parent = ReplicatedStorage
	return folder
end

function Remotes.InitServer()
	local folder = getFolder()
	for _, name in REMOTE_NAMES do
		if not folder:FindFirstChild(name) then
			local re = Instance.new("RemoteEvent")
			re.Name = name
			re.Parent = folder
		end
	end
end

function Remotes.Get(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild("LobbyRemotes")
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
