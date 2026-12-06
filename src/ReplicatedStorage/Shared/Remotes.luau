--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_FOLDER_NAME = "Remotes"

local REMOTE_NAMES = {
	"PunchHit",
	"TrashDamaged",
	"TrashBatchDamaged",
	"PickupScrap",
	"ThrowScrap",
	"PickupCube",
	"PlaceCubeOnGrid",
	"CompactorUpdated",
	"GridUpdated",
	"CubeSold",
	"BuyUpgrade",
	"UpgradePurchased",
	"MatchUpdated",
	"RequestRestartMatch",
	"RequestNextShift",
	"BuyFist",
	"FistUpdated",
	"SelectClass",
	"ClassUpdated",
	"UpgradeClassSkill",
	"ClassSkillUpdated",
	"UseClassSkill",
	"ClassSkillCast",
	"ShootClassProjectile",
	"ClassProjectileFired",
	"SpecialScrapPicked",
	"QuestUpdated",
	"OverdriveUpdated",
	"AbilityRequest",
	"PunchPlayer",
	"Knockback",
}

local Remotes = {}

local function getOrCreateFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(REMOTE_FOLDER_NAME)
	if folder and folder:IsA("Folder") then
		return folder
	end

	if RunService:IsServer() then
		local newFolder = Instance.new("Folder")
		newFolder.Name = REMOTE_FOLDER_NAME
		newFolder.Parent = ReplicatedStorage
		return newFolder
	end

	return ReplicatedStorage:WaitForChild(REMOTE_FOLDER_NAME) :: Folder
end

function Remotes.Get(name: string): RemoteEvent
	local folder = getOrCreateFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end

	if RunService:IsServer() then
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		return event
	end

	return folder:WaitForChild(name) :: RemoteEvent
end

function Remotes.InitServer()
	if not RunService:IsServer() then
		return
	end
	getOrCreateFolder()
	for _, name in REMOTE_NAMES do
		Remotes.Get(name)
	end
end

return Remotes
