--!strict
-- Pure gameplay math & progression rules (zero Roblox Instances/Vector3/CFrame so Lune can test headlessly).

export type SpecialScrapKind = "Standard" | "Copper" | "TechCore" | "BatteryCell" | "GoldenRelic"
export type MutationId = "None" | "Rusted" | "Volt" | "Toxic" | "Molten" | "Void"
export type FistId = "Boxing" | "ShockKnuckle" | "MagnetClaw" | "PlasmaHammer"
export type ClassId = "Fighter" | "Void"
export type QuestKind = "BreakPieces" | "StackCubes" | "CollectRare" | "MaxCombo" | "BreakHeavy"

export type MutationDef = {
	Id: MutationId,
	DisplayName: string,
	Multiplier: number,
	ColorRGB: { number },
	DarkRimRGB: { number },
}

export type CubeMutationResult = {
	CubeKind: string,
	DisplayName: string,
	Multiplier: number,
	IsHybrid: boolean,
	ColorRGB: { number },
	DarkRimRGB: { number },
}

export type SpecialScrapDef = {
	Id: SpecialScrapKind,
	DisplayName: string,
	ScrapUnits: number,
	CubeValueUnits: number,
	InstantCash: number,
	BatteryRestore: number,
	MainColorRGB: { number },
	AccentColorRGB: { number },
}

export type FistDef = {
	Id: FistId,
	Name: string,
	Tag: string,
	Cost: number,
	RequiredCubes: number,
	DamageBonus: number,
	CleaveBonus: number,
	CleaveRadiusBonus: number,
	PullOnBreakRadius: number,
	ChainEveryNHits: number,
	RareChanceBonus: number,
	GloveColorRGB: { number },
	TrailColor0RGB: { number },
	TrailColor1RGB: { number },
	Description: string,
}

export type ClassDef = {
	Id: ClassId,
	Name: string,
	Tag: string,
	Cost: number,
	RequiredCubes: number,
	AccentColorRGB: { number },
	BarrageTitle: string,
	Description: string,
	PerkSummary: string,
}

export type ClassBarrageSpec = {
	Unlocked: boolean,
	VisualInterval: number,
	ServerCooldown: number,
	AnimSpeedMult: number,
	CleaveBonus: number,
	RampHitsNeeded: number,
}

export type RoundSpec = {
	Round: number,
	DurationSeconds: number,
	QuotaCubes: number,
	HpScale: number,
	ValueMultiplier: number,
	RareBonus: number,
	ClearBonusCash: number,
	TargetPieceCount: number,
}

export type ShiftQuest = {
	Id: string,
	Kind: QuestKind,
	Title: string,
	Target: number,
	Progress: number,
	RewardCash: number,
	Completed: boolean,
}

local ScrapLoopMath = {}

ScrapLoopMath.SPECIAL_ORDER = {
	"Standard",
	"Copper",
	"TechCore",
	"BatteryCell",
	"GoldenRelic",
} :: { SpecialScrapKind }

ScrapLoopMath.MUTATION_ORDER = {
	"Rusted",
	"Volt",
	"Toxic",
	"Molten",
	"Void",
} :: { MutationId }

ScrapLoopMath.MUTATION_DEFS = {
	None = {
		Id = "None",
		DisplayName = "NORMAL",
		Multiplier = 1.0,
		ColorRGB = { 255, 220, 112 },
		DarkRimRGB = { 36, 24, 14 },
	},
	Rusted = {
		Id = "Rusted",
		DisplayName = "RUSTED",
		Multiplier = 1.25,
		ColorRGB = { 255, 142, 68 },
		DarkRimRGB = { 64, 28, 12 },
	},
	Volt = {
		Id = "Volt",
		DisplayName = "VOLT",
		Multiplier = 1.6,
		ColorRGB = { 82, 234, 255 },
		DarkRimRGB = { 16, 44, 68 },
	},
	Toxic = {
		Id = "Toxic",
		DisplayName = "TOXIC",
		Multiplier = 1.8,
		ColorRGB = { 136, 255, 118 },
		DarkRimRGB = { 18, 52, 20 },
	},
	Molten = {
		Id = "Molten",
		DisplayName = "MOLTEN",
		Multiplier = 2.4,
		ColorRGB = { 255, 92, 54 },
		DarkRimRGB = { 62, 16, 12 },
	},
	Void = {
		Id = "Void",
		DisplayName = "VOID",
		Multiplier = 3.8,
		ColorRGB = { 204, 118, 255 },
		DarkRimRGB = { 36, 12, 56 },
	},
} :: { [MutationId]: MutationDef }

export type FusionRecipe = {
	Id: string,
	DisplayName: string,
	MutA: MutationId,
	MutB: MutationId,
	MinEach: number,
	Multiplier: number,
	ColorRGB: { number },
	DarkRimRGB: { number },
}

ScrapLoopMath.FUSION_RECIPES = {
	{
		Id = "Starforged",
		DisplayName = "STARFORGED",
		MutA = "Molten",
		MutB = "Void",
		MinEach = 3,
		Multiplier = 5.5,
		ColorRGB = { 255, 198, 92 },
		DarkRimRGB = { 74, 16, 62 },
	},
	{
		Id = "BlightVoid",
		DisplayName = "BLIGHT VOID",
		MutA = "Toxic",
		MutB = "Void",
		MinEach = 3,
		Multiplier = 4.5,
		ColorRGB = { 186, 255, 128 },
		DarkRimRGB = { 44, 14, 68 },
	},
	{
		Id = "BioPlasma",
		DisplayName = "BIO-PLASMA",
		MutA = "Volt",
		MutB = "Toxic",
		MinEach = 3,
		Multiplier = 3.2,
		ColorRGB = { 98, 255, 224 },
		DarkRimRGB = { 14, 52, 48 },
	},
	{
		Id = "SlagCore",
		DisplayName = "SLAG-FORGED",
		MutA = "Rusted",
		MutB = "Molten",
		MinEach = 3,
		Multiplier = 2.9,
		ColorRGB = { 255, 124, 58 },
		DarkRimRGB = { 58, 20, 10 },
	},
} :: { FusionRecipe }

ScrapLoopMath.SPECIAL_DEFS = {
	Standard = {
		Id = "Standard",
		DisplayName = "CANDY SCRAP",
		ScrapUnits = 1,
		CubeValueUnits = 1,
		InstantCash = 0,
		BatteryRestore = 0,
		MainColorRGB = { 255, 206, 98 },
		AccentColorRGB = { 255, 236, 168 },
	},
	Copper = {
		Id = "Copper",
		DisplayName = "COPPER COIL",
		ScrapUnits = 1,
		CubeValueUnits = 2,
		InstantCash = 4,
		BatteryRestore = 0,
		MainColorRGB = { 255, 138, 66 },
		AccentColorRGB = { 255, 210, 150 },
	},
	TechCore = {
		Id = "TechCore",
		DisplayName = "TECH CORE",
		ScrapUnits = 2,
		CubeValueUnits = 3,
		InstantCash = 10,
		BatteryRestore = 0,
		MainColorRGB = { 98, 240, 255 },
		AccentColorRGB = { 198, 252, 255 },
	},
	BatteryCell = {
		Id = "BatteryCell",
		DisplayName = "BATTERY CELL",
		ScrapUnits = 1,
		CubeValueUnits = 1,
		InstantCash = 3,
		BatteryRestore = 22,
		MainColorRGB = { 132, 255, 146 },
		AccentColorRGB = { 212, 255, 216 },
	},
	GoldenRelic = {
		Id = "GoldenRelic",
		DisplayName = "GOLDEN RELIC",
		ScrapUnits = 2,
		CubeValueUnits = 4,
		InstantCash = 35,
		BatteryRestore = 10,
		MainColorRGB = { 255, 224, 72 },
		AccentColorRGB = { 255, 250, 190 },
	},
} :: { [SpecialScrapKind]: SpecialScrapDef }

ScrapLoopMath.FIST_ORDER = {
	"Boxing",
	"ShockKnuckle",
	"MagnetClaw",
	"PlasmaHammer",
} :: { FistId }

ScrapLoopMath.FIST_DEFS = {
	Boxing = {
		Id = "Boxing",
		Name = "CRIMSON JABBER",
		Tag = "STD",
		Cost = 0,
		RequiredCubes = 0,
		DamageBonus = 0,
		CleaveBonus = 0,
		CleaveRadiusBonus = 0,
		PullOnBreakRadius = 0,
		ChainEveryNHits = 0,
		RareChanceBonus = 0,
		GloveColorRGB = { 178, 58, 52 },
		TrailColor0RGB = { 255, 232, 204 },
		TrailColor1RGB = { 255, 178, 132 },
		Description = "Balanced starter boxing rig. Fast crisp jabs.",
	},
	ShockKnuckle = {
		Id = "ShockKnuckle",
		Name = "SHOCK KNUCKLE",
		Tag = "SHK",
		Cost = 220,
		RequiredCubes = 4,
		DamageBonus = 1,
		CleaveBonus = 2,
		CleaveRadiusBonus = 3.5,
		PullOnBreakRadius = 0,
		ChainEveryNHits = 0,
		RareChanceBonus = 0.03,
		GloveColorRGB = { 255, 174, 34 },
		TrailColor0RGB = { 255, 224, 106 },
		TrailColor1RGB = { 255, 132, 42 },
		Description = "+1 DMG, +2 AOE targets & +3.5m shockwave radius.",
	},
	MagnetClaw = {
		Id = "MagnetClaw",
		Name = "MAGNET CLAW",
		Tag = "MAG",
		Cost = 750,
		RequiredCubes = 12,
		DamageBonus = 2,
		CleaveBonus = 1,
		CleaveRadiusBonus = 1.5,
		PullOnBreakRadius = 18,
		ChainEveryNHits = 0,
		RareChanceBonus = 0.08,
		GloveColorRGB = { 92, 228, 212 },
		TrailColor0RGB = { 142, 255, 240 },
		TrailColor1RGB = { 98, 198, 255 },
		Description = "Auto-snatches drops on break & +8% Rare Scrap luck.",
	},
	PlasmaHammer = {
		Id = "PlasmaHammer",
		Name = "PLASMA BREAKER",
		Tag = "PLS",
		Cost = 2200,
		RequiredCubes = 28,
		DamageBonus = 4,
		CleaveBonus = 3,
		CleaveRadiusBonus = 5.0,
		PullOnBreakRadius = 12,
		ChainEveryNHits = 3,
		RareChanceBonus = 0.12,
		GloveColorRGB = { 255, 108, 168 },
		TrailColor0RGB = { 255, 236, 138 },
		TrailColor1RGB = { 255, 92, 168 },
		Description = "+4 DMG, +3 AOE, & 3rd hit triggers Plasma Blast!",
	},
} :: { [FistId]: FistDef }

ScrapLoopMath.CLASS_ORDER = {
	"Fighter",
	"Void",
} :: { ClassId }

ScrapLoopMath.CLASS_DEFS = {
	Fighter = {
		Id = "Fighter",
		Name = "FIGHTER",
		Tag = "FTR",
		Cost = 0,
		RequiredCubes = 0,
		AccentColorRGB = { 255, 134, 62 },
		BarrageTitle = "SCRAP BARRAGE",
		Description = "Frontline brawler built to shatter scrap mountains fast.",
		PerkSummary = "MAX FIST POWER -> HOLD [F] FOR SCRAP BARRAGE!",
	},
	Void = {
		Id = "Void",
		Name = "VOID",
		Tag = "VOD",
		Cost = 2500, -- placeholder: unlock price ($ vs Cubes) not decided yet
		RequiredCubes = 0,
		AccentColorRGB = { 150, 80, 255 },
		BarrageTitle = "SCRAP SINGULARITY",
		Description = "Throws a tiny black hole that swallows whole junk piles.",
		PerkSummary = "PRESS [F] -> BLACK HOLE EATS JUNK, BURSTS INTO SCRAP!",
	},
} :: { [ClassId]: ClassDef }

function ScrapLoopMath.GetClassBarrageSpec(
	classId: ClassId,
	powerLevel: number,
	maxPowerLevel: number,
	turboLevel: number,
	maxTurboLevel: number,
	isOverdrive: boolean
): ClassBarrageSpec
	if classId ~= "Fighter" or powerLevel < maxPowerLevel then
		return {
			Unlocked = false,
			VisualInterval = 0.14,
			ServerCooldown = 0.14,
			AnimSpeedMult = 1.0,
			CleaveBonus = 0,
			RampHitsNeeded = 2,
		}
	end

	local turboRatio = math.clamp((turboLevel - 1) / math.max(1, maxTurboLevel - 1), 0, 1)
	local visualInterval = 0.052 - 0.012 * turboRatio
	local serverCooldown = 1 / 12 - 0.018 * turboRatio -- 12 hits/s at base
	local animSpeed = 2.9 + 0.9 * turboRatio
	if isOverdrive then
		visualInterval *= 0.85
		serverCooldown *= 0.85
		animSpeed += 0.45
	end

	return {
		Unlocked = true,
		VisualInterval = math.max(0.034, visualInterval),
		ServerCooldown = math.max(0.065, serverCooldown),
		AnimSpeedMult = animSpeed,
		CleaveBonus = 2,
		RampHitsNeeded = 2,
	}
end

function ScrapLoopMath.BarrageHitDamage(punchDamage: number, mult: number): number
	return math.max(1, math.round(punchDamage * mult))
end

function ScrapLoopMath.CanStartBarrage(unlocked: boolean, active: boolean, now: number, cooldownUntil: number, power: number): boolean
	return unlocked and not active and now >= cooldownUntil and power > 0
end

function ScrapLoopMath.BarrageFinisherDamage(punchDamage: number, mult: number): number
	return math.max(1, math.round(punchDamage * mult))
end

-- Void: throw distance the server allows along the aim ray
function ScrapLoopMath.VoidThrowDistance(hitDist: number?, maxRange: number): number
	return math.clamp(hitDist or maxRange, 0, maxRange)
end

export type VoidCandidate = { Dist: number, IsCube: boolean, RecentlyHit: boolean }
-- Void: which candidates (indices, nearest first) get swallowed this tick
function ScrapLoopMath.VoidPickTargets(cands: { VoidCandidate }, radius: number, alreadyTaken: number, maxTotal: number): { number }
	local idx: { number } = {}
	for i, c in cands do
		if c.Dist <= radius and not c.IsCube and not c.RecentlyHit then
			table.insert(idx, i)
		end
	end
	table.sort(idx, function(a, b)
		return cands[a].Dist < cands[b].Dist
	end)
	local room = math.max(0, maxTotal - alreadyTaken)
	while #idx > room do
		table.remove(idx)
	end
	return idx
end

-- true when a running barrage must end: held past the max duration or out of power
function ScrapLoopMath.BarrageShouldStop(now: number, startedAt: number, maxDuration: number, power: number): boolean
	return now - startedAt >= maxDuration or power <= 0
end

ScrapLoopMath.COMBO_WINDOW_SEC = 3.0
ScrapLoopMath.OVERDRIVE_THRESHOLD = 8
ScrapLoopMath.OVERDRIVE_DURATION_SEC = 8.0

function ScrapLoopMath.ComputeComboState(prevCombo: number, dtSinceBreak: number): number
	if dtSinceBreak <= ScrapLoopMath.COMBO_WINDOW_SEC then
		return math.min(50, math.max(0, prevCombo) + 1)
	end
	return 1
end

function ScrapLoopMath.GetComboMultiplier(combo: number): number
	local clamped = math.max(0, combo)
	return 1.0 + math.min(clamped, 20) * 0.05
end

function ScrapLoopMath.ShouldTriggerOverdrive(combo: number): boolean
	return combo >= ScrapLoopMath.OVERDRIVE_THRESHOLD
end

function ScrapLoopMath.RollSpecialScrapKind(
	roll01: number,
	tierWeight: number,
	biome: string,
	roundNum: number,
	lowPowerRisk: boolean,
	deepYard: boolean,
	bonusChance: number
): SpecialScrapKind
	local r = math.clamp(roll01, 0, 0.999999)
	local roundBoost = math.min(0.12, math.max(0, roundNum - 1) * 0.02)
	local riskBoost = (if lowPowerRisk then 0.07 else 0) + (if deepYard then 0.05 else 0)
	local tierBoost = math.max(0, tierWeight - 1) * 0.04
	local luck = math.max(0, bonusChance) + roundBoost + riskBoost + tierBoost

	local goldenChance = math.min(0.12, 0.02 + luck * 0.25 + (if biome == "Industrial" then 0.01 else 0))
	local batteryChance = math.min(0.16, 0.045 + (if lowPowerRisk then 0.07 else 0) + luck * 0.15)
	local techChance = math.min(0.20, 0.055 + (if biome == "Industrial" then 0.04 else 0) + luck * 0.30)
	local copperChance =
		math.min(0.28, 0.12 + (if biome == "CarGraveyard" or biome == "MetalStrata" then 0.04 else 0) + luck * 0.30)

	if r < goldenChance then
		return "GoldenRelic"
	elseif r < goldenChance + batteryChance then
		return "BatteryCell"
	elseif r < goldenChance + batteryChance + techChance then
		return "TechCore"
	elseif r < goldenChance + batteryChance + techChance + copperChance then
		return "Copper"
	end
	return "Standard"
end

function ScrapLoopMath.GetRoundSpec(roundNum: number): RoundSpec
	local r = math.max(1, math.floor(roundNum))
	-- Round 1 starts snappy (120s, 3-cube quota, 0.75x HP) so new players get an early win, then scales up.
	local duration = math.min(300, 120 + (r - 1) * 30)
	local quotaCubes = if r == 1 then 3 elseif r == 2 then 5 elseif r == 3 then 8 else 8 + (r - 3) * 4
	local hpScale = if r == 1 then 0.75 else 1.0 + (r - 2) * 0.28
	local valueMult = 1.0 + (r - 1) * 0.25
	local rareBonus = math.min(0.20, (r - 1) * 0.03)
	local clearBonus = 90 + (r - 1) * 75
	local targetPieces = math.min(1150, 340 + (r - 1) * 160)

	return {
		Round = r,
		DurationSeconds = duration,
		QuotaCubes = quotaCubes,
		HpScale = hpScale,
		ValueMultiplier = valueMult,
		RareBonus = rareBonus,
		ClearBonusCash = clearBonus,
		TargetPieceCount = targetPieces,
	}
end

function ScrapLoopMath.ComputeBatteryDeathScrapLoss(currentScrap: number): number
	if currentScrap <= 0 then
		return 0
	end
	-- Lose 35% of loose unbanked scrap on battery zero (never cash, cubes, or upgrades).
	return math.min(currentScrap, math.max(1, math.floor(currentScrap * 0.35)))
end

function ScrapLoopMath.GetScrapdexBonusMultiplier(discoveredCount: number): number
	local count = math.max(0, math.floor(discoveredCount))
	-- +5% permanent cash bonus per discovered special scrap kind (max +25% across 5 kinds).
	return 1.0 + math.min(count, 5) * 0.05
end

function ScrapLoopMath.RollPieceMutation(
	roll01: number,
	biome: string,
	roundNum: number,
	isHeavy: boolean,
	deepYard: boolean,
	lowPowerRisk: boolean,
	bonusChance: number
): MutationId
	local r = math.clamp(roll01, 0, 0.999999)
	local roundBoost = math.min(0.10, math.max(0, roundNum - 1) * 0.02)
	local totalChance = 0.14
		+ roundBoost
		+ (if isHeavy then 0.05 else 0)
		+ (if deepYard then 0.04 else 0)
		+ (if lowPowerRisk then 0.05 else 0)
		+ math.max(0, bonusChance)

	if r >= math.min(0.45, totalChance) then
		return "None"
	end

	-- Normalize inside mutation slice [0, 1)
	local sub = r / math.max(0.001, math.min(0.45, totalChance))
	local voidW = 0.06 + (if roundNum >= 2 then 0.04 else 0) + (if deepYard then 0.04 else 0)
	local moltenW = 0.14 + (if isHeavy then 0.10 else 0)
	local toxicW = 0.24 + (if biome == "CarGraveyard" then 0.12 else 0)
	local voltW = 0.26 + (if biome == "Industrial" then 0.14 else 0)
	local rustedW = 0.30

	local sumW = voidW + moltenW + toxicW + voltW + rustedW
	local p = sub * sumW
	if p < voidW then
		return "Void"
	elseif p < voidW + moltenW then
		return "Molten"
	elseif p < voidW + moltenW + toxicW then
		return "Toxic"
	elseif p < voidW + moltenW + toxicW + voltW then
		return "Volt"
	end
	return "Rusted"
end

function ScrapLoopMath.ResolveCompactorCubeMutation(
	mutCounts: { [string]: number },
	capacity: number
): CubeMutationResult
	local cap = math.max(1, capacity)
	-- 1. Check Hybrid Fusion recipes first (highest multiplier wins)
	for _, recipe in ScrapLoopMath.FUSION_RECIPES do
		local cA = mutCounts[recipe.MutA] or 0
		local cB = mutCounts[recipe.MutB] or 0
		if cA >= recipe.MinEach and cB >= recipe.MinEach then
			return {
				CubeKind = recipe.Id,
				DisplayName = recipe.DisplayName,
				Multiplier = recipe.Multiplier,
				IsHybrid = true,
				ColorRGB = recipe.ColorRGB,
				DarkRimRGB = recipe.DarkRimRGB,
			}
		end
	end

	-- 2. Check Pure Mutation (>= 70% of batch same mutation)
	local bestMut: MutationId = "None"
	local bestCount = 0
	local weightedSum = 0
	local mutTotal = 0

	for _, mid in ScrapLoopMath.MUTATION_ORDER do
		local cnt = mutCounts[mid] or 0
		if cnt > 0 then
			mutTotal += cnt
			local def = ScrapLoopMath.MUTATION_DEFS[mid]
			weightedSum += cnt * def.Multiplier
			if cnt >= bestCount then
				bestCount = cnt
				bestMut = mid
			end
		end
	end

	local pureThreshold = math.max(1, math.ceil(cap * 0.7))
	if bestMut ~= "None" and bestCount >= pureThreshold then
		local def = ScrapLoopMath.MUTATION_DEFS[bestMut]
		return {
			CubeKind = def.Id,
			DisplayName = def.DisplayName,
			Multiplier = def.Multiplier,
			IsHybrid = false,
			ColorRGB = def.ColorRGB,
			DarkRimRGB = def.DarkRimRGB,
		}
	end

	-- 3. Mixed batch: weighted average with dominant aura if at least 3 mutated scrap
	if bestMut ~= "None" and mutTotal >= 3 then
		local normalCount = math.max(0, cap - mutTotal)
		local avgMult = (weightedSum + normalCount * 1.0) / cap
		local roundedMult = math.round(avgMult * 100) / 100
		local def = ScrapLoopMath.MUTATION_DEFS[bestMut]
		return {
			CubeKind = def.Id,
			DisplayName = "MIXED " .. def.DisplayName,
			Multiplier = math.max(1.05, roundedMult),
			IsHybrid = false,
			ColorRGB = def.ColorRGB,
			DarkRimRGB = def.DarkRimRGB,
		}
	end

	local norm = ScrapLoopMath.MUTATION_DEFS.None
	return {
		CubeKind = "None",
		DisplayName = norm.DisplayName,
		Multiplier = 1.0,
		IsHybrid = false,
		ColorRGB = norm.ColorRGB,
		DarkRimRGB = norm.DarkRimRGB,
	}
end

function ScrapLoopMath.ComputeCubeCashReward(
	baseCubeReward: number,
	roundValueMult: number,
	scrapdexMult: number,
	storedValueUnits: number,
	capacityUnits: number,
	mutationMult: number?
): (number, boolean)
	local cap = math.max(1, capacityUnits)
	local qualityRatio = math.clamp(storedValueUnits / cap, 1.0, 2.8)
	local mutM = math.max(1.0, mutationMult or 1.0)
	local isDenseGolden = qualityRatio >= 1.45 or mutM >= 1.6
	local total = math.round(baseCubeReward * roundValueMult * scrapdexMult * qualityRatio * mutM)
	return math.max(1, total), isDenseGolden
end

function ScrapLoopMath.BuildQuestsForRound(roundNum: number): { ShiftQuest }
	local r = math.max(1, math.floor(roundNum))
	local breakTarget = 16 + (r - 1) * 10
	local cubeTarget = math.max(2, math.min(12, 2 + (r - 1) * 2))
	local rareTarget = 2 + math.floor((r - 1) * 1.2)
	local comboTarget = math.min(16, 6 + (r - 1) * 2)
	local heavyTarget = 2 + (r - 1)

	local pool: { ShiftQuest } = {
		{
			Id = "Q_BREAK",
			Kind = "BreakPieces",
			Title = string.format("SMASH %d JUNK PIECES", breakTarget),
			Target = breakTarget,
			Progress = 0,
			RewardCash = 35 + (r - 1) * 25,
			Completed = false,
		},
		{
			Id = "Q_CUBES",
			Kind = "StackCubes",
			Title = string.format("DELIVER %d CUBES", cubeTarget),
			Target = cubeTarget,
			Progress = 0,
			RewardCash = 45 + (r - 1) * 30,
			Completed = false,
		},
		{
			Id = "Q_RARE",
			Kind = "CollectRare",
			Title = string.format("LOOT %d SPECIAL SCRAP", rareTarget),
			Target = rareTarget,
			Progress = 0,
			RewardCash = 40 + (r - 1) * 25,
			Completed = false,
		},
		{
			Id = "Q_COMBO",
			Kind = "MaxCombo",
			Title = string.format("HIT %dx BREAK COMBO", comboTarget),
			Target = comboTarget,
			Progress = 0,
			RewardCash = 30 + (r - 1) * 20,
			Completed = false,
		},
		{
			Id = "Q_HEAVY",
			Kind = "BreakHeavy",
			Title = string.format("CRUSH %d HEAVY JUNK", heavyTarget),
			Target = heavyTarget,
			Progress = 0,
			RewardCash = 50 + (r - 1) * 35,
			Completed = false,
		},
	}

	-- Always include Break + Cubes, rotate 3rd contract by round parity
	local thirdIdx = 3 + ((r - 1) % 3)
	return { pool[1], pool[2], pool[thirdIdx] }
end

return ScrapLoopMath
