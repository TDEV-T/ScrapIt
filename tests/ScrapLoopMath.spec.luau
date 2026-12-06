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
	assert(r1.DurationSeconds == 120)
	assert(r1.QuotaCubes == 3)
	assert(r1.HpScale < 1.0)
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
	assert(pure.CubeKind == "Volt" and not pure.IsHybrid and pure.Multiplier == 1.6)

	local fusion = ScrapLoopMath.ResolveCompactorCubeMutation({ Volt = 4, Toxic = 3 }, 10)
	assert(fusion.CubeKind == "BioPlasma" and fusion.IsHybrid and fusion.Multiplier == 3.2)

	local mixed = ScrapLoopMath.ResolveCompactorCubeMutation({ Rusted = 2, Volt = 2 }, 10)
	assert(mixed.CubeKind == "Volt" and not mixed.IsHybrid and mixed.Multiplier > 1.0 and mixed.Multiplier < 1.6)
end)

test("quests rotate and scale with round", function()
	local q1 = ScrapLoopMath.BuildQuestsForRound(1)
	local q2 = ScrapLoopMath.BuildQuestsForRound(2)
	assert(#q1 == 3 and #q2 == 3)
	assert(q1[3].Id ~= q2[3].Id)
	assert(q2[1].Target > q1[1].Target)
end)

test("fighter class is default and barrage unlocks strictly at max fist power", function()
	assert(ScrapLoopMath.CLASS_DEFS.Fighter ~= nil)
	assert(ScrapLoopMath.CLASS_ORDER[1] == "Fighter")

	local lockedLow = ScrapLoopMath.GetClassBarrageSpec("Fighter", 1, 10, 1, 8, false)
	assert(not lockedLow.Unlocked and lockedLow.CleaveBonus == 0)

	local lockedAlmost = ScrapLoopMath.GetClassBarrageSpec("Fighter", 9, 10, 8, 8, true)
	assert(not lockedAlmost.Unlocked)

	local unlockedBase = ScrapLoopMath.GetClassBarrageSpec("Fighter", 10, 10, 1, 8, false)
	local unlockedTurboOd = ScrapLoopMath.GetClassBarrageSpec("Fighter", 10, 10, 8, 8, true)
	assert(unlockedBase.Unlocked and unlockedBase.CleaveBonus == 2)
	assert(unlockedTurboOd.Unlocked)
	assert(unlockedTurboOd.VisualInterval < unlockedBase.VisualInterval)
	assert(unlockedTurboOd.ServerCooldown < unlockedBase.ServerCooldown)
	assert(unlockedTurboOd.VisualInterval >= 0.034)
	assert(unlockedTurboOd.ServerCooldown >= 0.065)
	assert(unlockedTurboOd.AnimSpeedMult > unlockedBase.AnimSpeedMult)
end)

test("barrage hits 12/s at base and 35% damage never drops below 1", function()
	local base = ScrapLoopMath.GetClassBarrageSpec("Fighter", 10, 10, 1, 8, false)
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

print(string.format("\nLune Suite: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("Test suite failed")
end
