--!strict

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

export type BotUpgradeStats = {
	Owned: boolean,
	BotCount: number,
	CargoCapacity: number,
	HarvestDamage: number,
	MoveSpeed: number,
	ActionCadence: number,
}

local Config = require(script.Parent:WaitForChild("Config"))
local FistSkinConfig = require(script.Parent:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(script.Parent:WaitForChild("GamePassConfig"))
local ScrapLoopMath = require(script.Parent:WaitForChild("ScrapLoopMath"))

local UpgradeConfig = {}

UpgradeConfig.ORDER = { "Power", "ScrapBag", "CubeRack", "Magnet", "Turbo", "Battery", "PowerSaver" } :: { UpgradeId }
UpgradeConfig.COMPACTOR_ORDER = { "Crusher", "HopperFeed", "DoubleCrush", "MutateBoost" } :: { UpgradeId }
UpgradeConfig.ABILITY_ORDER = { "BotUnit", "BotPower", "BotSpeed" } :: { UpgradeId }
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
	"BotSpeed",
} :: { UpgradeId }

local PUNCH_DAMAGE = { 1, 2, 3, 5, 7, 10, 13, 17 }
local PUNCH_CLEAVE = { 0, 0, 1, 1, 2, 3, 4, 5 }
local MAX_SCRAP = { 15, 25, 38, 55, 78, 108, 145, 200 }
local MAX_CUBES = { 5, 8, 11, 15, 19, 24 }
local MAGNET_RADIUS = { 0, 8, 12, 16, 21, 27, 34 }
local INTERACT_RANGE = { 14, 16, 18, 21, 24, 28, 32 }
local WALK_SPEED = { 17, 19, 21, 23, 25, 27.5, 30, 33 }
local PUNCH_COOLDOWN = { 0.25, 0.225, 0.20, 0.18, 0.16, 0.145, 0.13, 0.115 }
local COMPACT_DURATION = { 2.0, 1.7, 1.45, 1.2, 0.98, 0.78, 0.62, 0.48 }
local CUBE_REWARD = { 25, 34, 46, 62, 82, 108, 140, 180 }
local BULK_FEED_COUNT = { 4, 6, 8, 10 }
local DOUBLE_CUBE_CHANCE = { 0, 0.10, 0.20, 0.32, 0.45, 0.60 }
local MUTATION_BONUS_MULT = { 1.0, 1.15, 1.30, 1.50, 1.75, 2.00 }
local MAX_POWER = { 100, 125, 155, 190, 230, 280 }
local POWER_CHARGE = { 35, 45, 55, 68, 82, 100 }
local POWER_DRAIN_MULT = { 1.0, 0.88, 0.77, 0.67, 0.58, 0.50 }

local BOT_CAPACITY = { 10, 16, 24, 35, 50, 70 }
local BOT_HARVEST_DMG = { 2, 4, 6, 9, 13, 18 }
local BOT_MOVE_SPEED = { 16, 21, 26, 31, 37, 44 }
local BOT_CADENCE = { 0.65, 0.52, 0.42, 0.34, 0.26, 0.20 }

UpgradeConfig.DEFS = {
	Power = {
		Id = "Power",
		Category = "Status",
		Tag = "PWR",
		Name = "FIST POWER",
		MaxLevel = #PUNCH_DAMAGE,
		Costs = { 30, 80, 190, 420, 880, 1750, 3400 },
		ValuesText = {
			"1 DMG", "2 DMG (1-HIT LT)", "3 DMG +1 AOE", "5 DMG +1 AOE",
			"7 DMG +2 AOE", "10 DMG +3 AOE", "13 DMG +4 AOE", "17 DMG +5 AOE",
		},
	},
	ScrapBag = {
		Id = "ScrapBag",
		Category = "Status",
		Tag = "BAG",
		Name = "SCRAP CARGO",
		MaxLevel = #MAX_SCRAP,
		Costs = { 25, 70, 165, 360, 750, 1500, 2900 },
		ValuesText = {
			"15 CAP", "25 CAP", "38 CAP", "55 CAP",
			"78 CAP", "108 CAP", "145 CAP", "200 CAP",
		},
	},
	CubeRack = {
		Id = "CubeRack",
		Category = "Status",
		Tag = "RCK",
		Name = "CUBE RACK",
		MaxLevel = #MAX_CUBES,
		Costs = { 35, 95, 220, 480, 980 },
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
		Costs = { 45, 120, 280, 620, 1300, 2600 },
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
		Costs = { 35, 90, 210, 450, 920, 1800, 3400 },
		ValuesText = {
			"17 SPD / 0.25s", "19 SPD / 0.23s", "21 SPD / 0.20s", "23 SPD / 0.18s",
			"25 SPD / 0.16s", "27.5 SPD / 0.15s", "30 SPD / 0.13s", "33 SPD / 0.12s",
		},
	},
	Crusher = {
		Id = "Crusher",
		Category = "Compactor",
		Tag = "CRS",
		Name = "CRUSHER PRESS",
		MaxLevel = #CUBE_REWARD,
		Costs = { 50, 130, 300, 650, 1300, 2500, 4500 },
		ValuesText = {
			"$25 / 2.0s", "$34 / 1.7s", "$46 / 1.45s", "$62 / 1.2s",
			"$82 / 0.98s", "$108 / 0.78s", "$140 / 0.62s", "$180 / 0.48s",
		},
	},
	HopperFeed = {
		Id = "HopperFeed",
		Category = "Compactor",
		Tag = "FED",
		Name = "BULK LOADER",
		MaxLevel = #BULK_FEED_COUNT,
		Costs = { 65, 220, 680 },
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
		Costs = { 120, 320, 720, 1500, 3000 },
		ValuesText = {
			"0% 2x CUBE", "10% 2x CUBE", "20% 2x CUBE",
			"32% 2x CUBE", "45% 2x CUBE", "60% 2x CUBE",
		},
	},
	MutateBoost = {
		Id = "MutateBoost",
		Category = "Compactor",
		Tag = "MUT",
		Name = "MUTATE CORE",
		MaxLevel = #MUTATION_BONUS_MULT,
		Costs = { 140, 360, 800, 1650, 3200 },
		ValuesText = {
			"+0% MUT VAL", "+15% MUT VAL", "+30% MUT VAL",
			"+50% MUT VAL", "+75% MUT VAL", "+100% MUT VAL",
		},
	},
	Battery = {
		Id = "Battery",
		Category = "Status",
		Tag = "BAT",
		Name = "BATTERY CELL",
		MaxLevel = #MAX_POWER,
		Costs = { 45, 110, 240, 500, 1050 },
		ValuesText = {
			"100 CAP / 35/s", "125 CAP / 45/s", "155 CAP / 55/s",
			"190 CAP / 68/s", "230 CAP / 82/s", "280 CAP / 100/s",
		},
	},
	PowerSaver = {
		Id = "PowerSaver",
		Category = "Status",
		Tag = "ECO",
		Name = "ECO SERVO",
		MaxLevel = #POWER_DRAIN_MULT,
		Costs = { 55, 135, 290, 600, 1250 },
		ValuesText = {
			"100% DRAIN", "88% DRAIN", "77% DRAIN",
			"67% DRAIN", "58% DRAIN", "50% DRAIN",
		},
	},
	BotUnit = {
		Id = "BotUnit",
		Category = "Ability",
		Tag = "BOT",
		Name = "SCRAPBOT SQUAD",
		MaxLevel = 4,
		Costs = { 280, 950, 2600 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	BotPower = {
		Id = "BotPower",
		Category = "Ability",
		Tag = "BPW",
		Name = "BOT CARGO & PWR",
		MaxLevel = #BOT_CAPACITY,
		Costs = { 140, 340, 740, 1500, 2900 },
		ValuesText = {
			"10 CAP / 2 DMG", "16 CAP / 4 DMG", "24 CAP / 6 DMG",
			"35 CAP / 9 DMG", "50 CAP / 13 DMG", "70 CAP / 18 DMG",
		},
		Requires = "BotUnit",
	},
	BotSpeed = {
		Id = "BotSpeed",
		Category = "Ability",
		Tag = "BSP",
		Name = "BOT THRUSTERS",
		MaxLevel = #BOT_MOVE_SPEED,
		Costs = { 120, 300, 660, 1350, 2600 },
		ValuesText = {
			"16 SPD / 0.65s", "21 SPD / 0.52s", "26 SPD / 0.42s",
			"31 SPD / 0.34s", "37 SPD / 0.26s", "44 SPD / 0.20s",
		},
		Requires = "BotUnit",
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
	local unitLvl = UpgradeConfig.GetLevel(player, "BotUnit")
	local pwr = UpgradeConfig.GetLevel(player, "BotPower")
	local spd = UpgradeConfig.GetLevel(player, "BotSpeed")
	local hasExtraBot = GamePassConfig.IsOwned(player, "ExtraBot")
	local botCount = math.max(0, unitLvl - 1) + (if hasExtraBot then 1 else 0)
	if botCount == 0 and player:GetAttribute("Bot_Owned") == true then
		botCount = 1
	end
	local maxBots = Config.BOT_MAX_COUNT + (if hasExtraBot then 1 else 0)
	local cap = BOT_CAPACITY[pwr]
	if hasExtraBot then
		cap = math.round(cap * 1.5)
	end

	return {
		Owned = botCount > 0,
		BotCount = math.min(maxBots, botCount),
		CargoCapacity = cap,
		HarvestDamage = BOT_HARVEST_DMG[pwr],
		MoveSpeed = BOT_MOVE_SPEED[spd],
		ActionCadence = BOT_CADENCE[spd],
	}
end

return UpgradeConfig
