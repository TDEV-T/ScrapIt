--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("bytenet-max"))

export type PodSnapshot = {
	Id: number,
	State: string,
	HostUserId: number?,
	HostName: string?,
	MemberNames: { string },
	MemberUserIds: { number },
	MaxPlayers: number,
	FriendsOnly: boolean,
	Paused: boolean,
	TimeLeft: number,
}

return ByteNet.defineNamespace("ScrapItLobby", function()
	local none = ByteNet.definePacket({ value = ByteNet.nothing })
	return {
		packets = {
			ClientReady = none,
			RollClass = none,
			BuyOrEquipClass = ByteNet.definePacket({ value = ByteNet.string }),
			RollFistSkin = none,
			EquipFistSkin = ByteNet.definePacket({ value = ByteNet.string }),
			BuyFistSkin = ByteNet.definePacket({ value = ByteNet.string }),
			SellFistSkin = ByteNet.definePacket({ value = ByteNet.string }),
			BuyShopItem = ByteNet.definePacket({ value = ByteNet.string }),
			PromptGamePass = ByteNet.definePacket({ value = ByteNet.string }),
			FistSkinRolled = ByteNet.definePacket({ value = ByteNet.struct({
				SkinId = ByteNet.string,
				IsNew = ByteNet.bool,
				RefundScrap = ByteNet.uint32,
			}) }),
			QuickPlayTeleport = none,
			PodAction = ByteNet.definePacket({ value = ByteNet.struct({
				action = ByteNet.string,
				podId = ByteNet.optional(ByteNet.uint32),
			}) }),
			ClassRolled = ByteNet.definePacket({ value = ByteNet.struct({
				ClassId = ByteNet.string,
				IsNew = ByteNet.bool,
				SkillLevel = ByteNet.uint32,
				RefundScrap = ByteNet.uint32,
			}) }),
			LobbyNotify = ByteNet.definePacket({ value = ByteNet.struct({
				message = ByteNet.string,
				isError = ByteNet.bool,
			}) }),
			PodsSnapshot = ByteNet.definePacket({ value = ByteNet.array(ByteNet.struct({
				Id = ByteNet.uint32,
				State = ByteNet.string,
				HostUserId = ByteNet.optional(ByteNet.float64),
				HostName = ByteNet.optional(ByteNet.string),
				MemberNames = ByteNet.array(ByteNet.string),
				MemberUserIds = ByteNet.array(ByteNet.float64),
				MaxPlayers = ByteNet.uint8,
				FriendsOnly = ByteNet.bool,
				Paused = ByteNet.bool,
				TimeLeft = ByteNet.uint32,
			})) }),
		},
	}
end).packets
