--!strict

export type RarityId = "Common" | "Epic" | "Mythic"
export type ClassId = "Fighter" | "Blackhole" | "Gojo"

export type LobbyClassDef = {
	Id: ClassId,
	Name: string,
	Rarity: RarityId,
	Weight: number,
	DirectCost: number,
	SkillName: string,
	PerkSummary: string,
	PortraitImage: string,
	ColorRGB: { number },
}

local LobbyConfig = {
	LOBBY_PLACE_ID = 85058233035590,
	INGAME_PLACE_ID = 134226738632937,

	QUEUE_COUNTDOWN_SEC = 5,
	QUEUE_MAX_PLAYERS = 8,

	POD_COUNT = 4,
	POD_DEFAULT_MAX_PLAYERS = 4,
	POD_MIN_PLAYERS = 1,
	POD_MAX_PLAYERS = 4,
	POD_COUNTDOWN_SEC = 20,

	STARTER_LOBBY_SCRAP = 50,
	ROLL_COST = 50,
	DUPLICATE_SCRAP_REFUND = 20,
	MAX_CLASS_SKILL_LEVEL = 5,
	PITY_EPIC = 8,
	PITY_MYTHIC = 20,

	CLASS_ORDER = { "Fighter", "Blackhole", "Gojo" } :: { ClassId },
	CLASSES = {
		Fighter = {
			Id = "Fighter",
			Name = "FIGHTER",
			Rarity = "Common",
			Weight = 55,
			DirectCost = 0,
			SkillName = "ORA STAND RUSH",
			PerkSummary = "Fast melee punches + multi-arm Stand flurry.",
			PortraitImage = "rbxassetid://108702854935854",
			ColorRGB = { 255, 162, 66 },
		},
		Blackhole = {
			Id = "Blackhole",
			Name = "BLACKHOLE",
			Rarity = "Epic",
			Weight = 32,
			DirectCost = 180,
			SkillName = "SINGULARITY",
			PerkSummary = "Gravity vortex pulls scrap & crushes trash.",
			PortraitImage = "rbxassetid://137911582306950",
			ColorRGB = { 164, 92, 255 },
		},
		Gojo = {
			Id = "Gojo",
			Name = "GOJO",
			Rarity = "Mythic",
			Weight = 13,
			DirectCost = 420,
			SkillName = "HOLLOW PURPLE",
			PerkSummary = "Ranged cursed bolts + 56m Hollow Purple beam.",
			PortraitImage = "rbxassetid://104034812593234",
			ColorRGB = { 210, 92, 255 },
		},
	} :: { [ClassId]: LobbyClassDef },
}

function LobbyConfig.GetTotalWeight(): number
	local total = 0
	for _, cid in LobbyConfig.CLASS_ORDER do
		total += LobbyConfig.CLASSES[cid].Weight
	end
	return math.max(1, total)
end

function LobbyConfig.GetOddsPercent(classId: ClassId): number
	local def = LobbyConfig.CLASSES[classId]
	if not def then
		return 0
	end
	return math.round((def.Weight / LobbyConfig.GetTotalWeight()) * 1000) / 10
end

function LobbyConfig.RollClass(rng: Random, currentPity: number): (ClassId, number)
	local nextPity = currentPity + 1
	if nextPity >= LobbyConfig.PITY_MYTHIC then
		return "Gojo", 0
	end
	if nextPity >= LobbyConfig.PITY_EPIC then
		local epicTotal = LobbyConfig.CLASSES.Blackhole.Weight + LobbyConfig.CLASSES.Gojo.Weight
		local pick = rng:NextNumber(0, epicTotal)
		if pick <= LobbyConfig.CLASSES.Gojo.Weight then
			return "Gojo", 0
		end
		return "Blackhole", nextPity
	end

	local roll = rng:NextNumber(0, LobbyConfig.GetTotalWeight())
	local acc = 0
	for _, cid in LobbyConfig.CLASS_ORDER do
		acc += LobbyConfig.CLASSES[cid].Weight
		if roll <= acc then
			return cid, if cid == "Gojo" then 0 else nextPity
		end
	end
	return "Fighter", nextPity
end

return LobbyConfig
