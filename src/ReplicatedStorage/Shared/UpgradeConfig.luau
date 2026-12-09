--!strict

local Config = require(script.Parent:WaitForChild("Config"))
local FistSkinConfig = require(script.Parent:WaitForChild("FistSkinConfig"))
local GamePassConfig = require(script.Parent:WaitForChild("GamePassConfig"))
local ScrapLoopMath = require(script.Parent:WaitForChild("ScrapLoopMath"))

export type UpgradeId =
	"Power"
	| "Cleave"
	| "PunchSpeed"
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

UpgradeConfig.ORDER = { "Power", "Cleave", "PunchSpeed", "Turbo", "ScrapBag", "Magnet", "CubeRack", "Battery", "PowerSaver" } :: { UpgradeId }
UpgradeConfig.COMPACTOR_ORDER = { "Crusher", "HopperFeed", "DoubleCrush", "MutateBoost" } :: { UpgradeId }
UpgradeConfig.BOT_ROLES = { "Scrap", "Collector", "Delivery" } :: { BotRole }
UpgradeConfig.BOT_UNITS = { Scrap = "BotUnit", Collector = "CollectorUnit", Delivery = "DeliveryUnit" } :: { [BotRole]: UpgradeId }
UpgradeConfig.BOT_COLORS = {
	Scrap = Color3.fromRGB(255, 139, 57),
	Collector = Color3.fromRGB(88, 221, 133),
	Delivery = Color3.fromRGB(80, 189, 255),
} :: { [BotRole]: Color3 }
UpgradeConfig.ABILITY_ORDER = {
	"BotUnit", "CollectorUnit",
	"BotPower", "CollectorCargo",
	"BotAOE", "DeliveryUnit",
	"BotSpeed", "DeliveryCargo",
} :: { UpgradeId }
UpgradeConfig.ALL_ORDER = {
	"Power",
	"Cleave",
	"PunchSpeed",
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
local PUNCH_CLEAVE = { 0, 1, 2, 3, 4, 5, 6, 7 }
local MAX_SCRAP = { 15, 25, 40, 60, 85, 115, 150, 190 }
local MAX_CUBES = { 5, 8, 11, 15, 19, 24 }
local MAGNET_RADIUS = { Config.SCRAP_PICKUP_RADIUS, 9, 12, 15, 19, 24, 30 }
local INTERACT_RANGE = { 14, 16, 18, 21, 24, 28, 32 }
local WALK_SPEED = { 17, 19, 21, 23, 25, 27, 29, 31 }
local PUNCH_COOLDOWN = { Config.PUNCH_COOLDOWN, 0.31, 0.26, 0.215, 0.18, 0.15, 0.13, 0.115 }
local COMPACT_DURATION = { 2.0, 1.7, 1.45, 1.25, 1.05, 0.9, 0.76, 0.65 }
local CUBE_REWARD = { Config.CUBE_REWARD, 58, 72, 90, 108, 130, 155, 180 }
local CRUSHER_VALUES_TEXT = table.create(#CUBE_REWARD)
for level, reward in CUBE_REWARD do
	CRUSHER_VALUES_TEXT[level] = string.format("$%d / %gs", reward, COMPACT_DURATION[level])
end
local BULK_FEED_COUNT = { 4, 6, 8, 10 }
local DOUBLE_CUBE_CHANCE = { 0, 0.08, 0.14, 0.20, 0.27, 0.35 }
local MUTATION_BONUS_MULT = { 1.0, 1.08, 1.16, 1.25, 1.35, 1.45 }
local MAX_POWER = { 100, 125, 150, 175, 200, 230 }
local POWER_CHARGE = { 35, 45, 55, 65, 75, 85 }
local POWER_DRAIN_MULT = { 1.0, 0.92, 0.84, 0.77, 0.71, 0.65 }

local BOT_CAPACITY = { 10, 15, 22, 30, 40, 52 }
local BOT_HARVEST_DMG = { 2, 4, 6, 8, 12, 16 }
local BOT_MOVE_SPEED = { 10, 14, 19, 24, 30, 35 }
local BOT_HARVEST_CLEAVE = { 0, 1, 2, 3, 4, 5 }
local BOT_CUBE_CAPACITY = { 1, 2, 3, 4, 5 }

UpgradeConfig.DEFS = {
	Power = {
		Id = "Power",
		Category = "Status",
		Tag = "PWR",
		Name = "FIST POWER",
		MaxLevel = #PUNCH_DAMAGE,
		Costs = { 185, 440, 1020, 2200, 4500, 8500, 15500 },
		ValuesText = {
			"1 DMG", "2 DMG", "4 DMG", "6 DMG",
			"8 DMG", "12 DMG", "16 DMG", "22 DMG",
		},
	},
	Cleave = {
		Id = "Cleave",
		Category = "Status",
		Tag = "AOE",
		Name = "PUNCH AOE",
		MaxLevel = #PUNCH_CLEAVE,
		Costs = { 340, 840, 1800, 3600, 7000, 12800, 22000 },
		ValuesText = { "SINGLE TARGET", "+1 TARGET", "+2 TARGETS", "+3 TARGETS", "+4 TARGETS", "+5 TARGETS", "+6 TARGETS", "+7 TARGETS" },
	},
	PunchSpeed = {
		Id = "PunchSpeed",
		Category = "Status",
		Tag = "PCH",
		Name = "PUNCH SPEED",
		MaxLevel = #PUNCH_COOLDOWN,
		Costs = { 220, 560, 1250, 2600, 5100, 9200, 15500 },
		ValuesText = { "0.40s / HIT", "0.31s / HIT", "0.26s / HIT", "0.215s / HIT", "0.18s / HIT", "0.15s / HIT", "0.13s / HIT", "0.115s / HIT" },
	},
	ScrapBag = {
		Id = "ScrapBag",
		Category = "Status",
		Tag = "BAG",
		Name = "SCRAP CARGO",
		MaxLevel = #MAX_SCRAP,
		Costs = { 170, 400, 900, 1900, 3900, 7300, 13500 },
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
		Costs = { 240, 610, 1450, 3200, 6800 },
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
		Costs = { 290, 720, 1600, 3500, 6800, 12300 },
		ValuesText = {
			"6 STUDS", "9 STUDS", "12 STUDS", "15 STUDS",
			"19 STUDS", "24 STUDS", "30 STUDS",
		},
	},
	Turbo = {
		Id = "Turbo",
		Category = "Status",
		Tag = "TRB",
		Name = "WALK SPEED",
		MaxLevel = #WALK_SPEED,
		Costs = { 230, 590, 1300, 2800, 5500, 10000, 17000 },
		ValuesText = {
			"17 SPD", "19 SPD", "21 SPD", "23 SPD",
			"25 SPD", "27 SPD", "29 SPD", "31 SPD",
		},
	},
	Crusher = {
		Id = "Crusher",
		Category = "Compactor",
		Tag = "CRS",
		Name = "CRUSHER PRESS",
		MaxLevel = #CUBE_REWARD,
		Costs = { 460, 1150, 2600, 5300, 10000, 18000, 30000 },
		ValuesText = CRUSHER_VALUES_TEXT,
	},
	HopperFeed = {
		Id = "HopperFeed",
		Category = "Compactor",
		Tag = "FED",
		Name = "BULK LOADER",
		MaxLevel = #BULK_FEED_COUNT,
		Costs = { 440, 1650, 5100 },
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
		Costs = { 1250, 2900, 5800, 11500, 20500 },
		ValuesText = {
			"0% 2x CUBE", "8% 2x CUBE", "14% 2x CUBE",
			"20% 2x CUBE", "27% 2x CUBE", "35% 2x CUBE",
		},
	},
	MutateBoost = {
		Id = "MutateBoost",
		Category = "Compactor",
		Tag = "MUT",
		Name = "MUTATE CORE",
		MaxLevel = #MUTATION_BONUS_MULT,
		Costs = { 1050, 2500, 5200, 10200, 18000 },
		ValuesText = {
			"+0% MUT VAL", "+8% MUT VAL", "+16% MUT VAL",
			"+25% MUT VAL", "+35% MUT VAL", "+45% MUT VAL",
		},
	},
	Battery = {
		Id = "Battery",
		Category = "Status",
		Tag = "BAT",
		Name = "BATTERY CELL",
		MaxLevel = #MAX_POWER,
		Costs = { 245, 660, 1500, 3300, 7000 },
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
		Costs = { 330, 850, 1950, 4050, 8700 },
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
		Costs = { 750, 4400, 15000 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	BotPower = {
		Id = "BotPower",
		Category = "Ability",
		Tag = "BPW",
		Name = "SCRAPBOT DAMAGE",
		MaxLevel = #BOT_HARVEST_DMG,
		Costs = { 700, 1800, 3900, 7900, 14500 },
		ValuesText = { "2 DMG", "4 DMG", "6 DMG", "8 DMG", "12 DMG", "16 DMG" },
		Requires = "BotUnit",
	},
	BotAOE = {
		Id = "BotAOE",
		Category = "Ability",
		Tag = "AOE",
		Name = "SCRAPBOT CLEAVE",
		MaxLevel = #BOT_HARVEST_CLEAVE,
		Costs = { 1100, 2600, 5500, 11000, 19500 },
		ValuesText = { "SINGLE TARGET", "+1 TARGET", "+2 TARGETS", "+3 TARGETS", "+4 TARGETS", "+5 TARGETS" },
		Requires = "BotUnit",
	},
	CollectorUnit = {
		Id = "CollectorUnit",
		Category = "Ability",
		Tag = "COL",
		Name = "COLLECTOR BOT",
		MaxLevel = Config.BOT_MAX_COUNT + 1,
		Costs = { 1050, 5500, 18000 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	CollectorCargo = {
		Id = "CollectorCargo",
		Category = "Ability",
		Tag = "CAP",
		Name = "COLLECTOR CARGO",
		MaxLevel = #BOT_CAPACITY,
		Costs = { 950, 2200, 4600, 8800, 15200 },
		ValuesText = { "10 SCRAP", "15 SCRAP", "22 SCRAP", "30 SCRAP", "40 SCRAP", "52 SCRAP" },
		Requires = "CollectorUnit",
	},
	DeliveryUnit = {
		Id = "DeliveryUnit",
		Category = "Ability",
		Tag = "DLV",
		Name = "DELIVERY BOT",
		MaxLevel = Config.BOT_MAX_COUNT + 1,
		Costs = { 1700, 8300, 24500 },
		ValuesText = { "0 / 3 BOTS", "1 BOT ACTIVE", "2 BOTS ACTIVE", "3 BOTS ACTIVE" },
	},
	DeliveryCargo = {
		Id = "DeliveryCargo",
		Category = "Ability",
		Tag = "RCK",
		Name = "DELIVERY CARGO",
		MaxLevel = #BOT_CUBE_CAPACITY,
		Costs = { 1600, 3800, 8500, 16500 },
		ValuesText = { "1 CUBE", "2 CUBES", "3 CUBES", "4 CUBES", "5 CUBES" },
		Requires = "DeliveryUnit",
	},
	BotSpeed = {
		Id = "BotSpeed",
		Category = "Ability",
		Tag = "BSP",
		Name = "ALL BOT MOVE SPEED",
		MaxLevel = #BOT_MOVE_SPEED,
		Costs = { 650, 1750, 3800, 7800, 14000 },
		ValuesText = { "10 SPD", "14 SPD", "19 SPD", "24 SPD", "30 SPD", "35 SPD" },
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

UpgradeConfig.SKIP_PREVIEW_PRICE = 19

function UpgradeConfig.GetPlayerStats(player: Player): PlayerUpgradeStats
	local minimumHeadStartLevel = if GamePassConfig.IsOwned(player, "HeadStart") then 2 else 1
	local pwr = UpgradeConfig.GetLevel(player, "Power")
	local bag = math.max(minimumHeadStartLevel, UpgradeConfig.GetLevel(player, "ScrapBag"))
	local rck = UpgradeConfig.GetLevel(player, "CubeRack")
	local mag = math.max(minimumHeadStartLevel, UpgradeConfig.GetLevel(player, "Magnet"))
	local moveLevel = UpgradeConfig.GetLevel(player, "Turbo")
	local punchSpeed = UpgradeConfig.GetLevel(player, "PunchSpeed")
	local cleave = UpgradeConfig.GetLevel(player, "Cleave")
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
		punchSpeed,
		UpgradeConfig.DEFS.PunchSpeed.MaxLevel,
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
		PunchCleaveCount = PUNCH_CLEAVE[cleave] + fist.CleaveBonus,
		PunchCleaveRadius = 7.5 + fist.CleaveRadiusBonus,
		PunchCooldown = PUNCH_COOLDOWN[punchSpeed] * odCdMult,
		MaxScrap = MAX_SCRAP[bag],
		MaxCubes = MAX_CUBES[rck],
		MagnetRadius = MAGNET_RADIUS[mag] + passMagnetBonus,
		InteractRange = INTERACT_RANGE[mag] + (if hasAutoMagnet then 4 else 0),
		WalkSpeed = (WALK_SPEED[moveLevel] + odSpeed) * passSpeedMult,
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
