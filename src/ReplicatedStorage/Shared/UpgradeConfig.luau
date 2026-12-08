--!strict

local Config = require(script.Parent:WaitForChild("Config"))
local FistSkinConfig = require(script.Parent:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(script.Parent:WaitForChild("GamePassConfig"))
local ScrapLoopMath = require(script.Parent:WaitForChild("ScrapLoopMath"))

export type UpgradeId =
	"Power"
	| "ScrapBag"
	| "CubeRack"
	| "Magnet"
	| "Turbo"
	| "Crusher"
	| "HopperFeed"
	| "DoubleCrush"
	| "MutateBoost"
	| "Battery"
	| "PowerSaver"
	| "BotUnit"
	| "BotPower"
	| "BotAOE"
	| "CollectorUnit"
	| "CollectorCargo"
	| "DeliveryUnit"
	| "DeliveryCargo"
	| "BotSpeed"

export type UpgradeCategory = "Status" | "Compactor" | "Ability"

export type UpgradeDef = {
	Id: UpgradeId,
	Category: UpgradeCategory,
	Tag: string,
	Name: string,
	MaxLevel: number,
	Costs: { number },
	ValuesText: { string },
	Requires: UpgradeId?,
}

export type PlayerUpgradeStats = {
	PunchDamage: number,
	PunchCleaveCount: number,
	PunchCleaveRadius: number,
	PunchCooldown: number,
	MaxScrap: number,
	MaxCubes: number,
	MagnetRadius: number,
	InteractRange: number,
	WalkSpeed: number,
	CompactDuration: number,
	CubeReward: number,
	BulkFeedCount: number,
	AutoFeedUnlocked: boolean,
	DoubleCubeChance: number,
	MutationBonusMult: number,
	MaxPower: number,
	PowerChargePerSec: number,
	PowerDrainPerSec: number,
	RareChanceBonus: number,
	PullOnBreakRadius: number,
	ChainEveryNHits: number,
	EquippedFist: string,
	EquippedClass: ScrapLoopMath.ClassId,
	ClassSkillLevel: number,
	BarrageUnlocked: boolean,
	BarrageVisualInterval: number,
	BarrageCooldown: number,
	BarrageAnimSpeedMult: number,
	BarrageCleaveBonus: number,
	BarrageRampHits: number,
	PrimaryMode: ScrapLoopMath.PrimaryMode,
	ProjectileRange: number,
}

export type BotRole = "Scrap" | "Collector" | "Delivery"
export type BotUpgradeStats = {
	Counts: { [BotRole]: number },
	ScrapCapacity: number,
	CubeCapacity: number,
	HarvestDamage: number,
	HarvestCleave: number,
	MoveSpeed: number,
}

local UpgradeConfig = {}

UpgradeConfig.ORDER = { "Power", "ScrapBag", "CubeRack", "Magnet", "Turbo", "Battery", "PowerSaver" } :: { UpgradeId }
UpgradeConfig.COMPACTOR_ORDER = { "Crusher", "HopperFeed", "DoubleCrush", "MutateBoost" } :: { UpgradeId }
UpgradeConfig.BOT_ROLES = { "Scrap", "Collector", "Delivery" } :: { BotRole }
UpgradeConfig.BOT_UNITS = { Scrap = "BotUnit", Collector = "CollectorUnit", Delivery = "DeliveryUnit" } :: { [BotRole]: UpgradeId }
UpgradeConfig.BOT_COLORS = {
	Scrap = Color3.fromRGB(255, 139, 57),
	Collector = Color3.fromRGB(88, 221, 133),
	Delivery = Color3.fromRGB(80, 189, 255),
} :: { [BotRole]: Color3 }
UpgradeConfig.ABILITY_ORDER = {
	"BotUnit", "BotPower", "BotAOE",
	"CollectorUnit", "CollectorCargo",
	"DeliveryUnit", "DeliveryCargo",
	"BotSpeed",
} :: { UpgradeId }
UpgradeConfig.ALL_ORDER = {
	"Power",
	"ScrapBag",
	"CubeRack",
	"Magnet",
	"Turbo",
	"Battery",
	"PowerSaver",
	"Crusher",
	"HopperFeed",
	"DoubleCrush",
	"MutateBoost",
	"BotUnit",
	"BotPower",
	"BotAOE",
	"CollectorUnit",
	"CollectorCargo",
	"DeliveryUnit",
	"DeliveryCargo",
	"BotSpeed",
} :: { UpgradeId }

local PUNCH_DAMAGE = { 1, 2, 4, 6, 8, 12, 16, 22 }
local PUNCH_CLEAVE = { 0, 0, 1, 2, 3, 4, 5, 7 }
local MAX_SCRAP = { 15, 25, 40, 60, 85, 115, 150, 190 }
local MAX_CUBES = { 5, 8, 11, 15, 19, 24 }
local MAGNET_RADIUS = { 0, 8, 12, 16, 21, 27, 34 }
local INTERACT_RANGE = { 14, 16, 18, 21, 24, 28, 32 }
local WALK_SPEED = { 17, 19, 21, 23, 25, 27, 29, 31 }
local PUNCH_COOLDOWN = { 0.25, 0.225, 0.20, 0.18, 0.16, 0.145, 0.13, 0.115 }
local COMPACT_DURATION = { 2.0, 1.7, 1.45, 1.25, 1.05, 0.9, 0.76, 0.65 }
local CUBE_REWARD = { 25, 35, 47, 60, 75, 92, 110, 130 }
local BULK_FEED_COUNT = { 4, 6, 8, 10 }
local DOUBLE_CUBE_CHANCE = { 0, 0.10, 0.18, 0.26, 0.35, 0.45 }
local MUTATION_BONUS_MULT = { 1.0, 1.12, 1.24, 1.36, 1.48, 1.60 }
local MAX_POWER = { 100, 125, 150, 175, 200, 230 }
local POWER_CHARGE = { 35, 45, 55, 65, 75, 85 }
local POWER_DRAIN_MULT = { 1.0, 0.92, 0.84, 0.77, 0.71, 0.65 }

local BOT_CAPACITY = { 10, 15, 22, 30, 40, 52 }
local BOT_HARVEST_DMG = { 3, 4, 6, 8, 12, 16 }
local BOT_MOVE_SPEED = { 16, 19, 22, 26, 30, 35 }
local BOT_HARVEST_CLEAVE = { 0, 1, 2, 3, 4, 5 }
local BOT_CUBE_CAPACITY = { 1, 2, 3, 4, 5 }

UpgradeConfig.DEFS = {
	Power = {
		Id = "Power",
		Category = "Status",
		Tag = "PWR",
		Name = "FIST POWER",
		MaxLevel = #PUNCH_DAMAGE,
		Costs = { 25, 95, 240, 520, 1000, 1900, 3600 },
		ValuesText = {
			"1 DMG", "2 DMG", "4 DMG +1 AOE", "6 DMG +2 AOE",
			"8 DMG +3 AOE", "12 DMG +4 AOE", "16 DMG +5 AOE", "22 DMG +7 AOE",
		},
	},
	ScrapBag = {
		Id = "ScrapBag",
		Category = "Status",
		Tag = "BAG",
		Name = "SCRAP CARGO",
		MaxLevel = #MAX_SCRAP,
		Costs = { 25, 80, 190, 420, 850, 1600, 2900 },
		ValuesText = {
			"15 CAP", "25 CAP", "40 CAP", "60 CAP",
			"85 CAP", "115 CAP", "150 CAP", "190 CAP",
		},
	},
	CubeRack = {
		Id = "CubeRack",
		Category = "Status",
		Tag = "RCK",
		Name = "CUBE RACK",
		MaxLevel = #MAX_CUBES,
		Costs = { 45, 120, 280, 560, 1100 },
		ValuesText = {
			"5 CUBES", "8 CUBES", "11 CUBES",
			"15 CUBES", "19 CUBES", "24 CUBES",
		},
	},
	Magnet = {
		Id = "Magnet",
		Category = "Status",
		Tag = "MAG",
		Name = "AUTO MAGNET",
		MaxLevel = #MAGNET_RADIUS,
		Costs = { 55, 150, 340, 730, 1400, 2500 },
		ValuesText = {
			"MANUAL [E]", "8m AUTO-VAC", "12m AUTO-VAC", "16m AUTO-VAC",
			"21m AUTO-VAC", "27m AUTO-VAC", "34m AUTO-VAC",
		},
	},
	Turbo = {
		Id = "Turbo",
		Category = "Status",
		Tag = "TRB",
		Name = "TURBO SERVO",
		MaxLevel = #WALK_SPEED,
		Costs = { 40, 110, 260, 540, 1050, 1900, 3400 },
		ValuesText = {
			"17 SPD / 0.25s", "19 SPD / 0.23s", "21 SPD / 0.20s", "23 SPD / 0.18s",
			"25 SPD / 0.16s", "27 SPD / 0.15s", "29 SPD / 0.13s", "31 SPD / 0.12s",
		},
	},
	Crusher = {
		Id = "Crusher",
		Category = "Compactor",
		Tag = "CRS",
		Name = "CRUSHER PRESS",
		MaxLevel = #CUBE_REWARD,
		Costs = { 60, 165, 380, 800, 1500, 2700, 4600 },
		ValuesText = {
			"$25 / 2.0s", "$35 / 1.7s", "$47 / 1.45s", "$60 / 1.25s",
			"$75 / 1.05s", "$92 / 0.90s", "$110 / 0.76s", "$130 / 0.65s",
		},
	},
	HopperFeed = {
		Id = "HopperFeed",
		Category = "Compactor",
		Tag = "FED",
		Name = "BULK LOADER",
		MaxLevel = #BULK_FEED_COUNT,
		Costs = { 75, 250, 750 },
		ValuesText = {
			"4x FEED", "6x + AUTO-FEED", "8x + AUTO-FEED", "10x INSTANT LOAD",
		},
	},
	DoubleCrush = {
		Id = "DoubleCrush",
		Category = "Compactor",
		Tag = "2XC",
		Name = "TWIN COMPACT",
		MaxLevel = #DOUBLE_CUBE_CHANCE,
		Costs = { 180, 450, 950, 1800, 3200 },
		ValuesText = {
			"0% 2x CUBE", "10% 2x CUBE", "18% 2x CUBE",
			"26% 2x CUBE", "35% 2x CUBE", "45% 2x CUBE",
		},
	},
	MutateBoost = {
		Id = "MutateBoost",
		Category = "Compactor",
		Tag = "MUT",
		Name = "MUTATE CORE",
		MaxLevel = #MUTATION_BONUS_MULT,
		Costs = { 175, 420, 900, 1700, 3000 },
		ValuesText = {
			"+0% MUT VAL", "+12% MUT VAL", "+24% MUT VAL",
			"+36% MUT VAL", "+48% MUT VAL", "+60% MUT VAL",
		},
	},
	Battery = {
		Id = "Battery",
		Category = "Status",
		Tag = "BAT",
		Name = "BATTERY CELL",
		MaxLevel = #MAX_POWER,
		Costs = { 50, 125, 295, 630, 1200 },
		ValuesText = {
			"100 CAP / 35/s", "125 CAP / 45/s", "150 CAP / 55/s",
			"175 CAP / 65/s", "200 CAP / 75/s", "230 CAP / 85/s",
		},
	},
	PowerSaver = {
		Id = "PowerSaver",
		Category = "Status",
		Tag = "ECO",
		Name = "ECO SERVO",
		MaxLevel = #POWER_DRAIN_MULT,
		Costs = { 65, 165, 360, 750, 1400 },
		ValuesText = {
			"100% DRAIN", "92% DRAIN", "84% DRAIN",
			"77% DRAIN", "71% DRAIN", "65% DRAIN",
		},
	},
	BotUnit = {
		Id = "BotUnit",
		Category = "Ability",
		Tag = "BOT",
		Name = "SCRAPBOT",
		MaxLevel = Config.BOT_MAX_COUNT + 1,
		Costs = { 350, 1600, 4400 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	BotPower = {
		Id = "BotPower",
		Category = "Ability",
		Tag = "BPW",
		Name = "SCRAPBOT DAMAGE",
		MaxLevel = #BOT_HARVEST_DMG,
		Costs = { 150, 360, 760, 1500, 2600 },
		ValuesText = { "3 DMG", "4 DMG", "6 DMG", "8 DMG", "12 DMG", "16 DMG" },
		Requires = "BotUnit",
	},
	BotAOE = {
		Id = "BotAOE",
		Category = "Ability",
		Tag = "AOE",
		Name = "SCRAPBOT CLEAVE",
		MaxLevel = #BOT_HARVEST_CLEAVE,
		Costs = { 260, 620, 1350, 2600, 4500 },
		ValuesText = { "SINGLE TARGET", "+1 TARGET", "+2 TARGETS", "+3 TARGETS", "+4 TARGETS", "+5 TARGETS" },
		Requires = "BotUnit",
	},
	CollectorUnit = {
		Id = "CollectorUnit",
		Category = "Ability",
		Tag = "COL",
		Name = "COLLECTOR BOT",
		MaxLevel = Config.BOT_MAX_COUNT + 1,
		Costs = { 500, 1850, 4900 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	CollectorCargo = {
		Id = "CollectorCargo",
		Category = "Ability",
		Tag = "CAP",
		Name = "COLLECTOR CARGO",
		MaxLevel = #BOT_CAPACITY,
		Costs = { 220, 560, 1150, 2250, 3800 },
		ValuesText = { "10 SCRAP", "15 SCRAP", "22 SCRAP", "30 SCRAP", "40 SCRAP", "52 SCRAP" },
		Requires = "CollectorUnit",
	},
	DeliveryUnit = {
		Id = "DeliveryUnit",
		Category = "Ability",
		Tag = "DLV",
		Name = "DELIVERY BOT",
		MaxLevel = Config.BOT_MAX_COUNT + 1,
		Costs = { 650, 2200, 5500 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	DeliveryCargo = {
		Id = "DeliveryCargo",
		Category = "Ability",
		Tag = "RCK",
		Name = "DELIVERY CARGO",
		MaxLevel = #BOT_CUBE_CAPACITY,
		Costs = { 400, 950, 2100, 3900 },
		ValuesText = { "1 CUBE", "2 CUBES", "3 CUBES", "4 CUBES", "5 CUBES" },
		Requires = "DeliveryUnit",
	},
	BotSpeed = {
		Id = "BotSpeed",
		Category = "Ability",
		Tag = "BSP",
		Name = "ALL BOT MOVE SPEED",
		MaxLevel = #BOT_MOVE_SPEED,
		Costs = { 125, 300, 680, 1300, 2250 },
		ValuesText = { "16 SPD", "19 SPD", "22 SPD", "26 SPD", "30 SPD", "35 SPD" },
	},
} :: { [UpgradeId]: UpgradeDef }

function UpgradeConfig.AttrName(id: UpgradeId): string
	return "Upg_" .. id
end

function UpgradeConfig.GetLevel(player: Player, id: UpgradeId): number
	local def = UpgradeConfig.DEFS[id]
	local raw = player:GetAttribute(UpgradeConfig.AttrName(id))
	local lvl = if typeof(raw) == "number" then math.floor(raw) else 1
	return math.clamp(lvl, 1, def.MaxLevel)
end

function UpgradeConfig.IsUnlocked(player: Player, id: UpgradeId): boolean
	local def = UpgradeConfig.DEFS[id]
	if not def.Requires then
		return true
	end
	return UpgradeConfig.GetLevel(player, def.Requires) >= 2
end

function UpgradeConfig.GetCost(id: UpgradeId, currentLevel: number): number?
	local def = UpgradeConfig.DEFS[id]
	if currentLevel >= def.MaxLevel then
		return nil
	end
	return def.Costs[currentLevel]
end

function UpgradeConfig.GetCheapestAffordableCost(player: Player): (number?, boolean)
	local cash = (player:GetAttribute("Cash") :: number?) or 0
	local cheapest: number? = nil
	local canBuyAny = false
	for _, id in UpgradeConfig.ALL_ORDER do
		if UpgradeConfig.IsUnlocked(player, id) then
			local lvl = UpgradeConfig.GetLevel(player, id)
			local cost = UpgradeConfig.GetCost(id, lvl)
			if cost then
				if cheapest == nil or cost < cheapest then
					cheapest = cost
				end
				if cash >= cost then
					canBuyAny = true
				end
			end
		end
	end
	return cheapest, canBuyAny
end

function UpgradeConfig.GetEquippedFist(player: Player): ScrapLoopMath.FistId
	local raw = player:GetAttribute("EquippedFist")
	if typeof(raw) == "string" and ScrapLoopMath.FIST_DEFS[raw :: ScrapLoopMath.FistId] then
		return raw :: ScrapLoopMath.FistId
	end
	return "Boxing"
end

function UpgradeConfig.IsFistOwned(player: Player, fistId: ScrapLoopMath.FistId): boolean
	if fistId == "Boxing" then
		return true
	end
	return player:GetAttribute("Fist_" .. fistId) == true
end

function UpgradeConfig.GetEquippedFistSkin(player: Player): FistSkinConfig.FistSkinId
	local raw = player:GetAttribute("EquippedFistSkin")
	if FistSkinConfig.IsValidSkinId(raw) then
		return raw :: FistSkinConfig.FistSkinId
	end
	return FistSkinConfig.DEFAULT_SKIN
end

function UpgradeConfig.IsFistSkinOwned(player: Player, skinId: FistSkinConfig.FistSkinId): boolean
	if skinId == FistSkinConfig.DEFAULT_SKIN then
		return true
	end
	return player:GetAttribute("Skin_" .. skinId) == true
end

local IS_STUDIO = game:GetService("RunService"):IsStudio()

function UpgradeConfig.GetEquippedClass(player: Player): ScrapLoopMath.ClassId
	local forced = if IS_STUDIO then Config.DEV_FORCE_CLASS else nil
	if typeof(forced) == "string" and ScrapLoopMath.CLASS_DEFS[forced :: ScrapLoopMath.ClassId] then
		return forced :: ScrapLoopMath.ClassId
	end
	local raw = player:GetAttribute("EquippedClass")
	if typeof(raw) == "string" and ScrapLoopMath.CLASS_DEFS[raw :: ScrapLoopMath.ClassId] then
		return raw :: ScrapLoopMath.ClassId
	end
	return "Fighter"
end

function UpgradeConfig.IsClassOwned(player: Player, classId: ScrapLoopMath.ClassId): boolean
	if classId == "Fighter" or (IS_STUDIO and Config.DEV_ABILITY_ALWAYS_ON) then
		return true
	end
	return player:GetAttribute("Class_" .. classId) == true
end

function UpgradeConfig.GetClassSkillLevel(player: Player, classId: ScrapLoopMath.ClassId): number
	local raw = player:GetAttribute("ClassSkill_" .. classId)
	local lvl = if typeof(raw) == "number" then math.floor(raw) else 1
	return math.clamp(lvl, 1, ScrapLoopMath.MAX_CLASS_SKILL_LEVEL)
end

function UpgradeConfig.GetDiscoveredCount(player: Player): number
	local count = 0
	for _, kind in ScrapLoopMath.SPECIAL_ORDER do
		if kind == "Standard" or player:GetAttribute("Dex_" .. kind) == true then
			count += 1
		end
	end
	return count
end

function UpgradeConfig.GetPlayerStats(player: Player): PlayerUpgradeStats
	local pwr = UpgradeConfig.GetLevel(player, "Power")
	local bag = UpgradeConfig.GetLevel(player, "ScrapBag")
	local rck = UpgradeConfig.GetLevel(player, "CubeRack")
	local mag = UpgradeConfig.GetLevel(player, "Magnet")
	local trb = UpgradeConfig.GetLevel(player, "Turbo")
	local crs = UpgradeConfig.GetLevel(player, "Crusher")
	local fed = UpgradeConfig.GetLevel(player, "HopperFeed")
	local dbl = UpgradeConfig.GetLevel(player, "DoubleCrush")
	local mut = UpgradeConfig.GetLevel(player, "MutateBoost")
	local bat = UpgradeConfig.GetLevel(player, "Battery")
	local eco = UpgradeConfig.GetLevel(player, "PowerSaver")

	local fistId = UpgradeConfig.GetEquippedFist(player)
	local fist = ScrapLoopMath.FIST_DEFS[fistId] or ScrapLoopMath.FIST_DEFS.Boxing
	local classId = UpgradeConfig.GetEquippedClass(player)
	local classDef = ScrapLoopMath.CLASS_DEFS[classId] or ScrapLoopMath.CLASS_DEFS.Fighter
	local classSkillLevel = UpgradeConfig.GetClassSkillLevel(player, classId)

	local odUntil = (player:GetAttribute("OverdriveUntil") :: number?) or 0
	local isOverdrive = odUntil > workspace:GetServerTimeNow()
	local odDmg = if isOverdrive then 1 else 0
	local odSpeed = if isOverdrive then Config.OVERDRIVE_WALK_SPEED_BONUS else 0
	local odCdMult = if isOverdrive then Config.OVERDRIVE_COOLDOWN_MULT else 1.0

	local barrageSpec = ScrapLoopMath.GetClassBarrageSpec(
		classId,
		if IS_STUDIO and Config.DEV_ABILITY_ALWAYS_ON then UpgradeConfig.DEFS.Power.MaxLevel else pwr,
		UpgradeConfig.DEFS.Power.MaxLevel,
		trb,
		UpgradeConfig.DEFS.Turbo.MaxLevel,
		isOverdrive
	)

	local shiftBatBonus = math.max(0, (player:GetAttribute("ActiveShiftBatteryBonus") :: number?) or 0)
	local shiftLuckBonus = math.max(0, (player:GetAttribute("ActiveShiftLuck") :: number?) or 0)
	local hasAutoMagnet = GamePassConfig.IsOwned(player, "AutoMagnet")
	local hasVip = GamePassConfig.IsOwned(player, "VipScrapper")
	local passMagnetBonus = if hasAutoMagnet then 16 else 0
	local passSpeedMult = if hasVip then 1.25 else 1.0
	local passBatteryBonus = if hasVip then 50 else 0

	return {
		PunchDamage = PUNCH_DAMAGE[pwr] + fist.DamageBonus + odDmg,
		PunchCleaveCount = PUNCH_CLEAVE[pwr] + fist.CleaveBonus,
		PunchCleaveRadius = 7.5 + fist.CleaveRadiusBonus,
		PunchCooldown = PUNCH_COOLDOWN[trb] * odCdMult,
		MaxScrap = MAX_SCRAP[bag],
		MaxCubes = MAX_CUBES[rck],
		MagnetRadius = MAGNET_RADIUS[mag] + passMagnetBonus,
		InteractRange = INTERACT_RANGE[mag] + (if hasAutoMagnet then 4 else 0),
		WalkSpeed = (WALK_SPEED[trb] + odSpeed) * passSpeedMult,
		CompactDuration = COMPACT_DURATION[crs],
		CubeReward = CUBE_REWARD[crs],
		BulkFeedCount = BULK_FEED_COUNT[fed],
		AutoFeedUnlocked = fed >= 2 or hasAutoMagnet,
		DoubleCubeChance = DOUBLE_CUBE_CHANCE[dbl],
		MutationBonusMult = MUTATION_BONUS_MULT[mut],
		MaxPower = MAX_POWER[bat] + shiftBatBonus + passBatteryBonus,
		PowerChargePerSec = POWER_CHARGE[bat],
		PowerDrainPerSec = Config.POWER_DRAIN_PER_SEC * POWER_DRAIN_MULT[eco],
		RareChanceBonus = fist.RareChanceBonus + shiftLuckBonus,
		PullOnBreakRadius = fist.PullOnBreakRadius,
		ChainEveryNHits = fist.ChainEveryNHits,
		EquippedFist = fistId,
		EquippedClass = classId,
		ClassSkillLevel = classSkillLevel,
		BarrageUnlocked = barrageSpec.Unlocked,
		BarrageVisualInterval = barrageSpec.VisualInterval,
		BarrageCooldown = barrageSpec.ServerCooldown,
		BarrageAnimSpeedMult = barrageSpec.AnimSpeedMult,
		BarrageCleaveBonus = barrageSpec.CleaveBonus,
		BarrageRampHits = barrageSpec.RampHitsNeeded,
		PrimaryMode = classDef.PrimaryMode,
		ProjectileRange = classDef.ProjectileRange,
	}
end

function UpgradeConfig.GetBotStats(player: Player): BotUpgradeStats
	return {
		Counts = {
			Scrap = UpgradeConfig.GetLevel(player, "BotUnit") - 1,
			Collector = UpgradeConfig.GetLevel(player, "CollectorUnit") - 1,
			Delivery = UpgradeConfig.GetLevel(player, "DeliveryUnit") - 1,
		},
		ScrapCapacity = BOT_CAPACITY[UpgradeConfig.GetLevel(player, "CollectorCargo")],
		CubeCapacity = BOT_CUBE_CAPACITY[UpgradeConfig.GetLevel(player, "DeliveryCargo")],
		HarvestDamage = BOT_HARVEST_DMG[UpgradeConfig.GetLevel(player, "BotPower")],
		HarvestCleave = BOT_HARVEST_CLEAVE[UpgradeConfig.GetLevel(player, "BotAOE")],
		MoveSpeed = BOT_MOVE_SPEED[UpgradeConfig.GetLevel(player, "BotSpeed")],
	}
end

return UpgradeConfig
