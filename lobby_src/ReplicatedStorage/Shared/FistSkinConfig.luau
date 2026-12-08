--!strict

export type SkinRarity = "Common" | "Rare" | "Epic" | "Mythic"
export type SkinRigMode = "Boxing" | "MechHand" | "Socket"

export type FistSkinId =
	"CrimsonClassic"
	| "ScrapIron"
	| "HazardBumper"
	| "VoltDriver"
	| "MechProto"
	| "ToxicCrusher"
	| "MoltenForge"
	| "VoidSingularity"
	| "GoldenRelic"

export type FistSkinDef = {
	Id: FistSkinId,
	Name: string,
	Tag: string,
	Rarity: SkinRarity,
	RigMode: SkinRigMode,
	Weight: number, -- 0 = not in Gacha pool (Starter or Shop Exclusive)
	ShopCost: number?, -- non-nil = directly purchasable in Lobby Shop
	ShopExclusive: boolean,
	DuplicateRefund: number,
	SalvageScrap: number, -- 0 = unsellable (Starter)
	AccentRGB: { number },
	SecondaryRGB: { number },
	TrailColor0RGB: { number },
	TrailColor1RGB: { number },
	Description: string,
}

export type ShopItemId = "ShiftFloat" | "LuckyCharm" | "OverchargeCell"

export type ShopItemDef = {
	Id: ShopItemId,
	Name: string,
	Tag: string,
	Cost: number,
	MaxStock: number,
	ColorRGB: { number },
	Description: string,
}

local FistSkinConfig = {}

FistSkinConfig.DEFAULT_SKIN = "CrimsonClassic" :: FistSkinId
FistSkinConfig.ROLL_COST = 40
FistSkinConfig.PITY_RARE = 5
FistSkinConfig.PITY_EPIC = 10
FistSkinConfig.PITY_MYTHIC = 20

FistSkinConfig.RARITY_COLORS = {
	Common = { 196, 206, 224 },
	Rare = { 82, 214, 255 },
	Epic = { 210, 92, 255 },
	Mythic = { 255, 206, 66 },
} :: { [SkinRarity]: { number } }

FistSkinConfig.SKIN_ORDER = {
	"CrimsonClassic",
	"ScrapIron",
	"HazardBumper",
	"VoltDriver",
	"MechProto",
	"ToxicCrusher",
	"MoltenForge",
	"VoidSingularity",
	"GoldenRelic",
} :: { FistSkinId }

FistSkinConfig.SKINS = {
	CrimsonClassic = {
		Id = "CrimsonClassic",
		Name = "CRIMSON JABBER",
		Tag = "STD",
		Rarity = "Common",
		RigMode = "Boxing",
		Weight = 0,
		ShopCost = nil,
		ShopExclusive = false,
		DuplicateRefund = 0,
		SalvageScrap = 0,
		AccentRGB = { 178, 58, 52 },
		SecondaryRGB = { 232, 220, 204 },
		TrailColor0RGB = { 255, 232, 204 },
		TrailColor1RGB = { 255, 178, 132 },
		Description = "Standard-issue red leather mech boxing rig.",
	},
	ScrapIron = {
		Id = "ScrapIron",
		Name = "SCRAP IRON",
		Tag = "IRN",
		Rarity = "Common",
		RigMode = "Socket",
		Weight = 40,
		ShopCost = 45,
		ShopExclusive = false,
		DuplicateRefund = 15,
		SalvageScrap = 15,
		AccentRGB = { 156, 168, 184 },
		SecondaryRGB = { 76, 84, 96 },
		TrailColor0RGB = { 236, 242, 255 },
		TrailColor1RGB = { 148, 166, 192 },
		Description = "Bolted steel knuckle plates forged from yard scrap.",
	},
	HazardBumper = {
		Id = "HazardBumper",
		Name = "HAZARD BUMPER",
		Tag = "HZD",
		Rarity = "Common",
		RigMode = "Socket",
		Weight = 34,
		ShopCost = 55,
		ShopExclusive = false,
		DuplicateRefund = 18,
		SalvageScrap = 18,
		AccentRGB = { 255, 196, 46 },
		SecondaryRGB = { 42, 46, 56 },
		TrailColor0RGB = { 255, 228, 112 },
		TrailColor1RGB = { 255, 146, 42 },
		Description = "Caution-striped hydraulic ram bumper with heavy studs.",
	},
	VoltDriver = {
		Id = "VoltDriver",
		Name = "VOLT DRIVER",
		Tag = "VLT",
		Rarity = "Rare",
		RigMode = "Socket",
		Weight = 22,
		ShopCost = 110,
		ShopExclusive = false,
		DuplicateRefund = 28,
		SalvageScrap = 32,
		AccentRGB = { 72, 232, 255 },
		SecondaryRGB = { 34, 52, 82 },
		TrailColor0RGB = { 188, 252, 255 },
		TrailColor1RGB = { 56, 186, 255 },
		Description = "Twin-coil arc knuckles crackling with neon voltage.",
	},
	MechProto = {
		Id = "MechProto",
		Name = "MECH PROTO-X",
		Tag = "MKX",
		Rarity = "Rare",
		RigMode = "MechHand",
		Weight = 18,
		ShopCost = 95,
		ShopExclusive = false,
		DuplicateRefund = 28,
		SalvageScrap = 30,
		AccentRGB = { 112, 246, 194 },
		SecondaryRGB = { 52, 74, 108 },
		TrailColor0RGB = { 186, 255, 232 },
		TrailColor1RGB = { 78, 212, 255 },
		Description = "Articulated 5-finger prototype servo-hand rig.",
	},
	ToxicCrusher = {
		Id = "ToxicCrusher",
		Name = "TOXIC CRUSHER",
		Tag = "TOX",
		Rarity = "Epic",
		RigMode = "Socket",
		Weight = 10,
		ShopCost = nil,
		ShopExclusive = false,
		DuplicateRefund = 45,
		SalvageScrap = 55,
		AccentRGB = { 124, 255, 96 },
		SecondaryRGB = { 38, 58, 42 },
		TrailColor0RGB = { 196, 255, 148 },
		TrailColor1RGB = { 72, 214, 78 },
		Description = "Pressurized acid-vial gauntlet built for heavy demolition.",
	},
	MoltenForge = {
		Id = "MoltenForge",
		Name = "MOLTEN FORGE",
		Tag = "MLT",
		Rarity = "Epic",
		RigMode = "Socket",
		Weight = 8,
		ShopCost = nil,
		ShopExclusive = false,
		DuplicateRefund = 45,
		SalvageScrap = 60,
		AccentRGB = { 255, 94, 46 },
		SecondaryRGB = { 56, 28, 24 },
		TrailColor0RGB = { 255, 220, 118 },
		TrailColor1RGB = { 255, 72, 34 },
		Description = "Superheated furnace pistons with glowing slag vents.",
	},
	VoidSingularity = {
		Id = "VoidSingularity",
		Name = "VOID SINGULARITY",
		Tag = "VOD",
		Rarity = "Mythic",
		RigMode = "Socket",
		Weight = 4,
		ShopCost = nil,
		ShopExclusive = false,
		DuplicateRefund = 80,
		SalvageScrap = 120,
		AccentRGB = { 198, 96, 255 },
		SecondaryRGB = { 28, 18, 48 },
		TrailColor0RGB = { 226, 152, 255 },
		TrailColor1RGB = { 82, 224, 255 },
		Description = "Orbital gravity-ring gauntlet bending wasteland debris.",
	},
	GoldenRelic = {
		Id = "GoldenRelic",
		Name = "GOLDEN RELIC",
		Tag = "GLD",
		Rarity = "Mythic",
		RigMode = "Socket",
		Weight = 0,
		ShopCost = 240,
		ShopExclusive = true,
		DuplicateRefund = 120,
		SalvageScrap = 120,
		AccentRGB = { 255, 214, 64 },
		SecondaryRGB = { 88, 62, 18 },
		TrailColor0RGB = { 255, 246, 168 },
		TrailColor1RGB = { 255, 178, 36 },
		Description = "Shop-exclusive solid gold championship breaker fist.",
	},
} :: { [FistSkinId]: FistSkinDef }

FistSkinConfig.SHOP_ITEM_ORDER = {
	"ShiftFloat",
	"LuckyCharm",
	"OverchargeCell",
} :: { ShopItemId }

FistSkinConfig.SHOP_ITEMS = {
	ShiftFloat = {
		Id = "ShiftFloat",
		Name = "SHIFT CASH FLOAT",
		Tag = "+$150",
		Cost = 35,
		MaxStock = 3,
		ColorRGB = { 122, 248, 146 },
		Description = "Start your next Ingame Shift with +$150 Cash (stacks up to 3x).",
	},
	LuckyCharm = {
		Id = "LuckyCharm",
		Name = "LUCKY MAGNET CHARM",
		Tag = "+LUCK",
		Cost = 45,
		MaxStock = 1,
		ColorRGB = { 82, 224, 255 },
		Description = "+5% Rare Scrap & Mutation chance for your next Ingame Shift.",
	},
	OverchargeCell = {
		Id = "OverchargeCell",
		Name = "OVERCHARGE CELL",
		Tag = "+40 BAT",
		Cost = 50,
		MaxStock = 1,
		ColorRGB = { 255, 206, 66 },
		Description = "+40 Max Battery capacity for your next Ingame Shift.",
	},
} :: { [ShopItemId]: ShopItemDef }

function FistSkinConfig.FindFistAssets(): Instance?
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	return if assets then assets:FindFirstChild("Fists") else nil
end

function FistSkinConfig.FindHead(skinId: string): Instance?
	local fists = FistSkinConfig.FindFistAssets()
	local heads = if fists then fists:FindFirstChild("Heads") else nil
	if heads then
		if skinId == FistSkinConfig.DEFAULT_SKIN then
			return heads:FindFirstChild("Default")
		end
		local skins = heads:FindFirstChild("Skins")
		return if skins then skins:FindFirstChild(skinId) else nil
	end
	local legacy = game:GetService("ReplicatedStorage"):FindFirstChild("FistSkinModels")
	return if legacy then legacy:FindFirstChild(skinId) else nil
end

function FistSkinConfig.IsValidSkinId(raw: unknown): boolean
	return typeof(raw) == "string" and FistSkinConfig.SKINS[raw :: FistSkinId] ~= nil
end

function FistSkinConfig.GetTotalGachaWeight(minRarity: SkinRarity?): number
	local rank = { Common = 1, Rare = 2, Epic = 3, Mythic = 4 }
	local minRank = if minRarity then rank[minRarity] else 1
	local total = 0
	for _, id in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[id]
		if def.Weight > 0 and rank[def.Rarity] >= minRank then
			total += def.Weight
		end
	end
	return math.max(1, total)
end

function FistSkinConfig.GetOddsPercent(skinId: FistSkinId): number
	local def = FistSkinConfig.SKINS[skinId]
	if not def or def.Weight <= 0 then
		return 0
	end
	return math.round((def.Weight / FistSkinConfig.GetTotalGachaWeight()) * 1000) / 10
end

function FistSkinConfig.RollFistSkin(rng: { NextNumber: (any, number, number) -> number }?, currentPity: number): (FistSkinId, number)
	local nextPity = math.max(0, math.floor(currentPity)) + 1
	if nextPity >= FistSkinConfig.PITY_MYTHIC then
		return "VoidSingularity", 0
	end

	local minRarity: SkinRarity? = nil
	if nextPity >= FistSkinConfig.PITY_EPIC then
		minRarity = "Epic"
	elseif nextPity >= FistSkinConfig.PITY_RARE then
		minRarity = "Rare"
	end

	local rank = { Common = 1, Rare = 2, Epic = 3, Mythic = 4 }
	local minRank = if minRarity then rank[minRarity] else 1
	local total = FistSkinConfig.GetTotalGachaWeight(minRarity)
	local roll = if rng then rng:NextNumber(0, total) else math.random() * total
	local acc = 0

	for _, id in FistSkinConfig.SKIN_ORDER do
		local def = FistSkinConfig.SKINS[id]
		if def.Weight > 0 and rank[def.Rarity] >= minRank then
			acc += def.Weight
			if roll <= acc then
				local outPity = if def.Rarity == "Mythic" then 0 else nextPity
				return id, outPity
			end
		end
	end

	return "ScrapIron", nextPity
end

function FistSkinConfig.GetCanSellSkin(skinId: FistSkinId, isOwned: boolean): (boolean, number)
	local def = FistSkinConfig.SKINS[skinId]
	if not def or not isOwned or def.SalvageScrap <= 0 then
		return false, 0
	end
	return true, def.SalvageScrap
end

return FistSkinConfig
