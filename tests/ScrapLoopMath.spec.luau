--!strict
-- Headless Lune test suite for ScrapLoopMath boundary conditions.

local ScrapLoopMath = require("../src/ReplicatedStorage/Shared/ScrapLoopMath")

local passed = 0
local failed = 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print(string.format("[PASS] %s", name))
	else
		failed += 1
		print(string.format("[FAIL] %s -> %s", name, tostring(err)))
	end
end

test("combo increments within window and resets past window", function()
	assert(ScrapLoopMath.ComputeComboState(0, 1.0) == 1)
	assert(ScrapLoopMath.ComputeComboState(4, 2.9) == 5)
	assert(ScrapLoopMath.ComputeComboState(4, ScrapLoopMath.COMBO_WINDOW_SEC) == 5)
	assert(ScrapLoopMath.ComputeComboState(10, ScrapLoopMath.COMBO_WINDOW_SEC + 0.01) == 1)
end)

test("overdrive triggers strictly at threshold", function()
	assert(not ScrapLoopMath.ShouldTriggerOverdrive(ScrapLoopMath.OVERDRIVE_THRESHOLD - 1))
	assert(ScrapLoopMath.ShouldTriggerOverdrive(ScrapLoopMath.OVERDRIVE_THRESHOLD))
	assert(ScrapLoopMath.GetComboMultiplier(0) == 1.0)
	assert(ScrapLoopMath.GetComboMultiplier(20) == 2.0)
	assert(ScrapLoopMath.GetComboMultiplier(40) == 2.0)
end)

test("special scrap roll respects tier bounds and low-power luck", function()
	local topRoll = ScrapLoopMath.RollSpecialScrapKind(0.0, 1, "Standard", 1, false, false, 0)
	assert(topRoll == "GoldenRelic")
	local bottomRoll = ScrapLoopMath.RollSpecialScrapKind(0.99, 1, "Standard", 1, false, false, 0)
	assert(bottomRoll == "Standard")
	local riskyBattery = ScrapLoopMath.RollSpecialScrapKind(0.04, 1, "Standard", 1, true, true, 0)
	assert(riskyBattery == "BatteryCell" or riskyBattery == "GoldenRelic")
end)

test("round 1 starts accessible and scales smoothly", function()
	local r1 = ScrapLoopMath.GetRoundSpec(1)
	local r4 = ScrapLoopMath.GetRoundSpec(4)
	assert(r1.QuotaCubes == 5)
	assert(r1.HpScale == 1.0)
	assert(r4.QuotaCubes > r1.QuotaCubes)
	assert(r4.ValueMultiplier > r1.ValueMultiplier)
	assert(r4.HpScale > r1.HpScale)
end)

test("battery death scrap loss only takes 35% of loose scrap and never negatives", function()
	assert(ScrapLoopMath.ComputeBatteryDeathScrapLoss(0) == 0)
	assert(ScrapLoopMath.ComputeBatteryDeathScrapLoss(1) == 1)
	assert(ScrapLoopMath.ComputeBatteryDeathScrapLoss(10) == 3)
	assert(ScrapLoopMath.ComputeBatteryDeathScrapLoss(20) == 7)
end)

test("cube reward marks dense golden cubes when quality ratio >= 1.45", function()
	local normalCash, normalGold = ScrapLoopMath.ComputeCubeCashReward(25, 1.0, 1.0, 10, 10)
	assert(normalCash == 25 and not normalGold)
	local richCash, richGold = ScrapLoopMath.ComputeCubeCashReward(25, 1.0, 1.0, 18, 10)
	assert(richCash == 45 and richGold)
	local mutCash, mutGold = ScrapLoopMath.ComputeCubeCashReward(25, 1.0, 1.0, 10, 10, 3.2)
	assert(mutCash == 80 and mutGold)
end)

test("piece mutation roll stays within chance bounds and assigns None above cap", function()
	local noneMut = ScrapLoopMath.RollPieceMutation(0.95, "Industrial", 1, false, false, false, 0)
	assert(noneMut == "None")
	local gotMut = ScrapLoopMath.RollPieceMutation(0.01, "Industrial", 3, true, true, true, 0.05)
	assert(gotMut ~= "None")
end)

test("compactor resolves pure, hybrid fusion, and mixed cube mutations", function()
	local pure = ScrapLoopMath.ResolveCompactorCubeMutation({ Volt = 7 }, 10)
	assert(pure.CubeKind == "Volt" and not pure.IsHybrid and pure.Multiplier == 1.55)

	local fusion = ScrapLoopMath.ResolveCompactorCubeMutation({ Volt = 4, Toxic = 3 }, 10)
	assert(fusion.CubeKind == "BioPlasma" and fusion.IsHybrid and fusion.Multiplier == 3.0)

	local mixed = ScrapLoopMath.ResolveCompactorCubeMutation({ Rusted = 2, Volt = 2 }, 10)
	assert(mixed.CubeKind == "Volt" and not mixed.IsHybrid and mixed.Multiplier > 1.0 and mixed.Multiplier < 1.55)
end)

test("quests rotate and scale with round", function()
	local q1 = ScrapLoopMath.BuildQuestsForRound(1)
	local q2 = ScrapLoopMath.BuildQuestsForRound(2)
	assert(#q1 == 3 and #q2 == 3)
	assert(q1[1].Kind == "BreakPieces" and q1[1].Target == 8)
	assert(q1[2].Kind == "StackCubes" and q1[2].Target == 1)
	assert(q1[2].RewardCash == 120 and q2[2].RewardCash == 45)
	assert(q1[3].Id ~= q2[3].Id)
	assert(q2[1].Target > q1[1].Target)
end)

test("all classes retain their primary modes and skill behavior", function()
	assert(#ScrapLoopMath.CLASS_ORDER == 5)
	assert(ScrapLoopMath.CLASS_DEFS.Fighter.PrimaryMode == "Melee")
	assert(ScrapLoopMath.CLASS_DEFS.Blackhole.PrimaryMode == "Melee")
	assert(ScrapLoopMath.CLASS_DEFS.Gojo.PrimaryMode == "Melee")
	assert(ScrapLoopMath.CLASS_DEFS.Gojo.ProjectileRange == 0)
	assert(ScrapLoopMath.CLASS_DEFS.Void.SkillName == "SCRAP SINGULARITY")
	assert(ScrapLoopMath.GetClassSkillUpgradeCost("Void", 1) == nil)

	local f1 = ScrapLoopMath.GetClassSkillSpec("Fighter", 1, 10)
	local f5 = ScrapLoopMath.GetClassSkillSpec("Fighter", 5, 10)
	assert(f5.Cooldown < f1.Cooldown and f5.TickCount > f1.TickCount and f5.FinisherDamage > f1.FinisherDamage)

	local b1 = ScrapLoopMath.GetClassSkillSpec("Blackhole", 1, 10)
	local b5 = ScrapLoopMath.GetClassSkillSpec("Blackhole", 5, 10)
	assert(b5.PullRadius > b1.PullRadius and b5.Radius > b1.Radius and b5.Cooldown < b1.Cooldown)

	local g1 = ScrapLoopMath.GetClassSkillSpec("Gojo", 1, 10)
	local g5 = ScrapLoopMath.GetClassSkillSpec("Gojo", 5, 10)
	assert(g5.Radius > g1.Radius and g5.FinisherDamage > g1.FinisherDamage and g5.Cooldown < g1.Cooldown)

	assert(ScrapLoopMath.GetClassSkillUpgradeCost("Fighter", 1) ~= nil)
	assert(ScrapLoopMath.GetClassSkillUpgradeCost("Fighter", ScrapLoopMath.MAX_CLASS_SKILL_LEVEL) == nil)
end)

test("only max-level Blackhole compacts loose scrap", function()
	local maxLevel = ScrapLoopMath.MAX_CLASS_SKILL_LEVEL
	for level = 1, maxLevel - 1 do
		assert(not ScrapLoopMath.GetClassSkillSpec("Blackhole", level, 10).CompactsScrap)
	end
	assert(ScrapLoopMath.GetClassSkillSpec("Blackhole", maxLevel, 10).CompactsScrap)
	assert(not ScrapLoopMath.GetClassSkillSpec("Fighter", maxLevel, 10).CompactsScrap)
	assert(not ScrapLoopMath.GetClassSkillSpec("Gojo", maxLevel, 10).CompactsScrap)
end)

test("ComputeEndLobbyScrap awards full, quota, and partial scrap", function()
	local full1 = ScrapLoopMath.ComputeEndLobbyScrap(1, true, true, 1)
	local full3 = ScrapLoopMath.ComputeEndLobbyScrap(3, true, true, 1)
	local quota1 = ScrapLoopMath.ComputeEndLobbyScrap(1, false, true, 0.8)
	local partial1 = ScrapLoopMath.ComputeEndLobbyScrap(1, false, false, 0.5)
	local zero = ScrapLoopMath.ComputeEndLobbyScrap(1, false, false, 0)
	assert(full1 == 100 and full3 > full1)
	assert(quota1 > 0 and quota1 < full1)
	assert(partial1 >= 5 and partial1 < quota1)
	assert(zero == 0)
end)

test("barrage hits 12/s at base and 35% damage never drops below 1", function()
	local base = ScrapLoopMath.GetClassBarrageSpec("Fighter", 8, 8, 1, 8, false)
	assert(math.abs(1 / base.ServerCooldown - 12) < 0.01)
	assert(ScrapLoopMath.BarrageHitDamage(10, 0.35) == 4)
	assert(ScrapLoopMath.BarrageHitDamage(1, 0.35) == 1)
end)

test("barrage finisher hits 3x the normal punch", function()
	assert(ScrapLoopMath.BarrageFinisherDamage(10, 3) == 30)
	assert(ScrapLoopMath.BarrageFinisherDamage(0, 3) == 1)
end)

test("void throw distance is clamped to max range", function()
	assert(ScrapLoopMath.VoidThrowDistance(10, 40) == 10)
	assert(ScrapLoopMath.VoidThrowDistance(100, 40) == 40)
	assert(ScrapLoopMath.VoidThrowDistance(nil, 40) == 40) -- aimed at sky: lands at max range
end)

test("void picks nearest valid pieces up to the cap", function()
	local c = {
		{ Dist = 5, IsCube = false, RecentlyHit = false },
		{ Dist = 2, IsCube = true, RecentlyHit = false }, -- cube: never
		{ Dist = 3, IsCube = false, RecentlyHit = true }, -- being punched: skip
		{ Dist = 30, IsCube = false, RecentlyHit = false }, -- out of radius
		{ Dist = 1, IsCube = false, RecentlyHit = false },
	}
	local picked = ScrapLoopMath.VoidPickTargets(c, 18, 0, 25)
	assert(#picked == 2 and picked[1] == 5 and picked[2] == 1)
	local capped = ScrapLoopMath.VoidPickTargets(c, 18, 24, 25)
	assert(#capped == 1 and capped[1] == 5)
end)

test("barrage start/stop rules: unlock, cooldown, power, max duration", function()
	assert(ScrapLoopMath.CanStartBarrage(true, false, 10, 10, 5))
	assert(not ScrapLoopMath.CanStartBarrage(false, false, 10, 0, 5))
	assert(not ScrapLoopMath.CanStartBarrage(true, true, 10, 0, 5))
	assert(not ScrapLoopMath.CanStartBarrage(true, false, 9.9, 10, 5))
	assert(not ScrapLoopMath.CanStartBarrage(true, false, 10, 0, 0))
	assert(not ScrapLoopMath.BarrageShouldStop(12.9, 10, 3, 5))
	assert(ScrapLoopMath.BarrageShouldStop(13, 10, 3, 5))
	assert(ScrapLoopMath.BarrageShouldStop(11, 10, 3, 0))
end)

test("RankMatchPlayers sorts by contribution and marks top active player as MVP", function()
	local ranked = ScrapLoopMath.RankMatchPlayers({
		{ UserId = 202, DisplayName = "Bob", Breaks = 40, Cubes = 1, BonusCash = 100 },
		{ UserId = 101, DisplayName = "Alice", Breaks = 30, Cubes = 2, BonusCash = 120 },
		{ UserId = 303, DisplayName = "Idle", Breaks = 0, Cubes = 0, BonusCash = 20 },
	})
	assert(#ranked == 3)
	assert(ranked[1].UserId == 101 and ranked[1].IsMvp == true) -- 30 + 50 = 80 > 40 + 25 = 65
	assert(ranked[2].UserId == 202 and ranked[2].IsMvp == false)
	assert(ranked[3].UserId == 303 and ranked[3].IsMvp == false)

	local allZero = ScrapLoopMath.RankMatchPlayers({
		{ UserId = 1, DisplayName = "Zero", Breaks = 0, Cubes = 0, BonusCash = 0 },
	})
	assert(not allZero[1].IsMvp)
end)

print(string.format("\nLune Suite: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("Test suite failed")
end
