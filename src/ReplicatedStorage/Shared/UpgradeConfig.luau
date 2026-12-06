--!strict

export type UpgradeId =
	"Power"
	| "ScrapBag"
	| "CubeRack"
	| "Magnet"
	| "Turbo"
	| "Crusher"
	| "Battery"
	| "PowerSaver"
	| "BotUnit"
	| "BotPower"
	| "BotSpeed"

export type UpgradeCategory = "Status" | "Ability"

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
local ScrapLoopMath = require(script.Parent:WaitForChild("ScrapLoopMath"))

local UpgradeConfig = {}

UpgradeConfig.ORDER = { "Power", "ScrapBag", "CubeRack", "Magnet", "Turbo", "Crusher", "Battery", "PowerSaver" } :: { UpgradeId }
UpgradeConfig.ABILITY_ORDER = { "BotUnit", "BotPower", "BotSpeed" } :: { UpgradeId }
UpgradeConfig.ALL_ORDER = {
	"Power",
	"ScrapBag",
	"CubeRack",
	"Magnet",
	"Turbo",
	"Crusher",
	"Battery",
	"PowerSaver",
	"BotUnit",
	"BotPower",
	"BotSpeed",
} :: { UpgradeId }

local PUNCH_DAMAGE = { 1, 2, 3, 4, 6, 8, 11, 15, 20, 26 }
local PUNCH_CLEAVE = { 0, 0, 1, 1, 2, 2, 3, 3, 4, 5 }
local MAX_SCRAP = { 15, 22, 30, 42, 58, 78, 105, 140, 185, 250 }
local MAX_CUBES = { 6, 9, 12, 16, 21, 27, 35, 45 }
local MAGNET_RADIUS = { 0, 7, 10, 14, 18, 23, 29, 36 }
local INTERACT_RANGE = { 14, 16, 18, 21, 24, 27, 30, 34 }
local WALK_SPEED = { 16, 18.5, 21, 23.5, 26, 28.5, 31, 34 }
local PUNCH_COOLDOWN = { 0.25, 0.22, 0.195, 0.175, 0.155, 0.14, 0.125, 0.11 }
local COMPACT_DURATION = { 2.2, 1.85, 1.55, 1.25, 1.0, 0.8, 0.62, 0.48 }
local CUBE_REWARD = { 25, 34, 46, 62, 85, 115, 155, 210 }
local BULK_FEED_COUNT = { 1, 2, 3, 4, 5, 6, 8, 10 }
local MAX_POWER = { 100, 130, 165, 205, 250, 300, 360, 430 }
local POWER_CHARGE = { 25, 32, 40, 50, 62, 76, 92, 110 }
local POWER_DRAIN_MULT = { 1.0, 0.88, 0.76, 0.65, 0.55, 0.46, 0.38, 0.30 }

local BOT_CAPACITY = { 2, 4, 6, 8, 10, 14 }
local BOT_HARVEST_DMG = { 1, 2, 3, 4, 5, 6 }
local BOT_MOVE_SPEED = { 12, 16, 20, 25, 30, 36 }
local BOT_CADENCE = { 0.85, 0.70, 0.55, 0.42, 0.32, 0.24 }

UpgradeConfig.DEFS = {
	Power = {
		Id = "Power",
		Category = "Status",
		Tag = "PWR",
		Name = "FIST POWER",
		MaxLevel = #PUNCH_DAMAGE,
		Costs = { 25, 65, 140, 280, 540, 980, 1700, 2900, 4800 },
		ValuesText = {
			"1 DMG", "2 DMG (1-HIT LT)", "3 DMG +1 AOE", "4 DMG +1 AOE", "6 DMG +2 AOE",
			"8 DMG +2 AOE", "11 DMG +3 AOE", "15 DMG +3 AOE", "20 DMG +4 AOE", "26 DMG +5 AOE",
		},
	},
	ScrapBag = {
		Id = "ScrapBag",
		Category = "Status",
		Tag = "BAG",
		Name = "SCRAP CARGO",
		MaxLevel = #MAX_SCRAP,
		Costs = { 20, 55, 120, 240, 460, 840, 1450, 2500, 4200 },
		ValuesText = {
			"15 CAP", "22 CAP", "30 CAP", "42 CAP", "58 CAP",
			"78 CAP", "105 CAP", "140 CAP", "185 CAP", "250 CAP",
		},
	},
	CubeRack = {
		Id = "CubeRack",
		Category = "Status",
		Tag = "RCK",
		Name = "CUBE RACK",
		MaxLevel = #MAX_CUBES,
		Costs = { 35, 90, 200, 420, 820, 1550, 2800 },
		ValuesText = {
			"6 CUBES", "9 CUBES", "12 CUBES", "16 CUBES",
			"21 CUBES", "27 CUBES", "35 CUBES", "45 CUBES",
		},
	},
	Magnet = {
		Id = "Magnet",
		Category = "Status",
		Tag = "MAG",
		Name = "AUTO MAGNET",
		MaxLevel = #MAGNET_RADIUS,
		Costs = { 30, 85, 190, 390, 760, 1400, 2500 },
		ValuesText = {
			"MANUAL [E]", "7m AUTO-VAC", "10m AUTO-VAC", "14m AUTO-VAC",
			"18m AUTO-VAC", "23m AUTO-VAC", "29m AUTO-VAC", "36m AUTO-VAC",
		},
	},
	Turbo = {
		Id = "Turbo",
		Category = "Status",
		Tag = "TRB",
		Name = "TURBO SERVO",
		MaxLevel = #WALK_SPEED,
		Costs = { 30, 75, 165, 340, 680, 1280, 2300 },
		ValuesText = {
			"16 SPD / 0.25s", "18.5 SPD / 0.22s", "21 SPD / 0.20s", "23.5 SPD / 0.18s",
			"26 SPD / 0.16s", "28.5 SPD / 0.14s", "31 SPD / 0.13s", "34 SPD / 0.11s",
		},
	},
	Crusher = {
		Id = "Crusher",
		Category = "Status",
		Tag = "CRS",
		Name = "CRUSHER + BULK",
		MaxLevel = #CUBE_REWARD,
		Costs = { 45, 115, 260, 540, 1050, 1950, 3500 },
		ValuesText = {
			"$25 / 1x FEED", "$34 / 2x FEED", "$46 / 3x FEED", "$62 / 4x FEED",
			"$85 / 5x FEED", "$115 / 6x FEED", "$155 / 8x FEED", "$210 / 10x FEED",
		},
	},
	Battery = {
		Id = "Battery",
		Category = "Status",
		Tag = "BAT",
		Name = "BATTERY CELL",
		MaxLevel = #MAX_POWER,
		Costs = { 30, 80, 175, 360, 720, 1350, 2400 },
		ValuesText = {
			"100 CAP / 25/s", "130 CAP / 32/s", "165 CAP / 40/s", "205 CAP / 50/s",
			"250 CAP / 62/s", "300 CAP / 76/s", "360 CAP / 92/s", "430 CAP / 110/s",
		},
	},
	PowerSaver = {
		Id = "PowerSaver",
		Category = "Status",
		Tag = "ECO",
		Name = "ECO SERVO",
		MaxLevel = #POWER_DRAIN_MULT,
		Costs = { 35, 95, 210, 430, 850, 1600, 2800 },
		ValuesText = {
			"100% DRAIN", "88% DRAIN", "76% DRAIN", "65% DRAIN",
			"55% DRAIN", "46% DRAIN", "38% DRAIN", "30% DRAIN",
		},
	},
	BotUnit = {
		Id = "BotUnit",
		Category = "Ability",
		Tag = "BOT",
		Name = "SCRAPBOT SQUAD",
		MaxLevel = 4,
		Costs = { 100, 420, 1250 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	BotPower = {
		Id = "BotPower",
		Category = "Ability",
		Tag = "BPW",
		Name = "BOT CARGO & PWR",
		MaxLevel = #BOT_CAPACITY,
		Costs = { 80, 180, 360, 680, 1200 },
		ValuesText = {
			"2 CAP / 1 DMG", "4 CAP / 2 DMG", "6 CAP / 3 DMG",
			"8 CAP / 4 DMG", "10 CAP / 5 DMG", "14 CAP / 6 DMG",
		},
		Requires = "BotUnit",
	},
	BotSpeed = {
		Id = "BotSpeed",
		Category = "Ability",
		Tag = "BSP",
		Name = "BOT THRUSTERS",
		MaxLevel = #BOT_MOVE_SPEED,
		Costs = { 70, 160, 320, 600, 1050 },
		ValuesText = {
			"12 SPD / 0.85s", "16 SPD / 0.70s", "20 SPD / 0.55s",
			"25 SPD / 0.42s", "30 SPD / 0.32s", "36 SPD / 0.24s",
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

	return {
		PunchDamage = PUNCH_DAMAGE[pwr] + fist.DamageBonus + odDmg,
		PunchCleaveCount = PUNCH_CLEAVE[pwr] + fist.CleaveBonus,
		PunchCleaveRadius = 7.5 + fist.CleaveRadiusBonus,
		PunchCooldown = PUNCH_COOLDOWN[trb] * odCdMult,
		MaxScrap = MAX_SCRAP[bag],
		MaxCubes = MAX_CUBES[rck],
		MagnetRadius = MAGNET_RADIUS[mag],
		InteractRange = INTERACT_RANGE[mag],
		WalkSpeed = WALK_SPEED[trb] + odSpeed,
		CompactDuration = COMPACT_DURATION[crs],
		CubeReward = CUBE_REWARD[crs],
		BulkFeedCount = BULK_FEED_COUNT[crs],
		MaxPower = MAX_POWER[bat],
		PowerChargePerSec = POWER_CHARGE[bat],
		PowerDrainPerSec = Config.POWER_DRAIN_PER_SEC * POWER_DRAIN_MULT[eco],
		RareChanceBonus = fist.RareChanceBonus,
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
	local botCount = math.max(0, unitLvl - 1)
	if botCount == 0 and player:GetAttribute("Bot_Owned") == true then
		botCount = 1
	end

	return {
		Owned = botCount > 0,
		BotCount = math.min(Config.BOT_MAX_COUNT, botCount),
		CargoCapacity = BOT_CAPACITY[pwr],
		HarvestDamage = BOT_HARVEST_DMG[pwr],
		MoveSpeed = BOT_MOVE_SPEED[spd],
		ActionCadence = BOT_CADENCE[spd],
	}
end

return UpgradeConfig
