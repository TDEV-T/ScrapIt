--!strict
-- Headless Lune tests for the Barrier class rules (ScrapLoopMath) and its Config numbers.

local ScrapLoopMath = require("../src/ReplicatedStorage/Shared/ScrapLoopMath")
local fs = require("@lune/fs")

-- Config.luau builds Color3 values Lune doesn't have, so read the Barrier numbers from its text
local configText = fs.readFile("src/ReplicatedStorage/Shared/Config.luau")
local Config = setmetatable({}, {
	__index = function(_, key: string): number
		local raw = string.match(configText, "\n%s*" .. key .. " = ([%d%.e]+)")
		assert(raw, "Config." .. key .. " missing")
		return tonumber(raw) :: number
	end,
}) :: any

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

local R = Config.BARRIER_FIELD_RADIUS

test("config matches the design numbers", function()
	assert(Config.BARRIER_FIELD_RADIUS == 8)
	assert(Config.BARRIER_FIELD_DRAIN == 1.5)
	assert(Config.BARRIER_REPULSE_RADIUS_MIN < Config.BARRIER_REPULSE_RADIUS_MAX)
	assert(Config.BARRIER_REPULSE_COOLDOWN == 12)
	assert(Config.BARRIER_REPULSE_POWER_COST == 12)
end)

test("Barrier class is registered", function()
	assert(ScrapLoopMath.CLASS_DEFS.Barrier.Name == "BARRIER")
	assert(table.find(ScrapLoopMath.CLASS_ORDER, "Barrier") ~= nil)
	assert(ScrapLoopMath.GetClassSkillUpgradeCost("Barrier", 1) == nil)
end)

test("piece falling onto the field stops at the shell top", function()
	-- straight above center: top of sphere = cy + R
	local stop = ScrapLoopMath.BarrierFallStopY(0, 0, 0, 30, 0, 0, 5, 0, R)
	assert(stop == 5 + R, tostring(stop))
end)

test("shell is lower toward the edge", function()
	local stop = ScrapLoopMath.BarrierFallStopY(6, 0, 0, 30, 0, 0, 0, 0, R) :: number
	assert(math.abs(stop - math.sqrt(R * R - 36)) < 1e-9)
end)

test("piece half-width counts toward the field", function()
	assert(ScrapLoopMath.BarrierFallStopY(9, 0, 0, 30, 0, 0, 0, 0, R) == nil)
	assert(ScrapLoopMath.BarrierFallStopY(9, 0, 2, 30, 0, 0, 0, 0, R) ~= nil)
end)

test("piece outside the column falls freely", function()
	assert(ScrapLoopMath.BarrierFallStopY(R, 0, 0, 30, 0, 0, 0, 0, R) == nil)
	assert(ScrapLoopMath.BarrierFallStopY(20, 20, 1, 30, 0, 0, 0, 0, R) == nil)
end)

test("piece landing above the field is not caught", function()
	assert(ScrapLoopMath.BarrierFallStopY(0, 0, 0, 30, R + 1, 0, 0, 0, R) == nil)
end)

test("piece below the field is not caught", function()
	assert(ScrapLoopMath.BarrierFallStopY(0, 0, 0, -R - 1, -40, 0, 0, 0, R) == nil)
end)

test("piece already inside the field freezes in place", function()
	assert(ScrapLoopMath.BarrierFallStopY(0, 0, 0, 2, -5, 0, 0, 0, R) == 2)
end)

test("field opens only with power", function()
	assert(ScrapLoopMath.BarrierCanOpenField(1, Config.BARRIER_FIELD_MIN_POWER))
	assert(not ScrapLoopMath.BarrierCanOpenField(0.5, Config.BARRIER_FIELD_MIN_POWER))
end)

test("repulse needs cooldown and full power cost", function()
	local cost = Config.BARRIER_REPULSE_POWER_COST
	assert(ScrapLoopMath.BarrierCanRepulse(10, 10, cost, cost))
	assert(not ScrapLoopMath.BarrierCanRepulse(9.99, 10, cost, cost))
	assert(not ScrapLoopMath.BarrierCanRepulse(10, 10, cost - 0.01, cost))
end)

test("collapse damage: short drops harmless, scales with fall, capped", function()
	local function dmg(fall: number): number
		return ScrapLoopMath.CollapseDamage(
			fall,
			Config.COLLAPSE_DAMAGE_MIN_FALL,
			Config.COLLAPSE_DAMAGE_BASE,
			Config.COLLAPSE_DAMAGE_PER_STUD,
			Config.COLLAPSE_DAMAGE_MAX
		)
	end
	local minFall = Config.COLLAPSE_DAMAGE_MIN_FALL
	assert(dmg(minFall - 0.01) == 0)
	assert(dmg(minFall) == Config.COLLAPSE_DAMAGE_BASE)
	assert(dmg(minFall + 4) == Config.COLLAPSE_DAMAGE_BASE + 4 * Config.COLLAPSE_DAMAGE_PER_STUD)
	assert(dmg(1000) == Config.COLLAPSE_DAMAGE_MAX)
end)

test("collapse hit: only players inside the fall column", function()
	-- player feet 0..head 5, piece falls from 10 to 1, reach 3
	assert(ScrapLoopMath.CollapseHitsPlayer(2, 3, 0, 5, 10, 1))
	assert(not ScrapLoopMath.CollapseHitsPlayer(3.1, 3, 0, 5, 10, 1)) -- beside the column
	assert(not ScrapLoopMath.CollapseHitsPlayer(0, 3, 0, 5, 20, 6)) -- lands above the head
	assert(not ScrapLoopMath.CollapseHitsPlayer(0, 3, 12, 17, 10, 1)) -- player stands above the start
end)

test("piece stopped by the field never reaches the player inside", function()
	-- field radius R at root height 3: piece stops at top, player's head (root+2) stays below it
	local stop = ScrapLoopMath.BarrierFallStopY(0, 0, 1, 30, 0, 0, 3, 0, R) :: number
	assert(not ScrapLoopMath.CollapseHitsPlayer(0, 2.5, 0, 5, 30, stop))
end)

test("repulse charge: clamps 0..1 over the charge time", function()
	local T = Config.BARRIER_REPULSE_CHARGE_TIME
	assert(ScrapLoopMath.BarrierRepulseCharge(0, T) == 0)
	assert(math.abs(ScrapLoopMath.BarrierRepulseCharge(T / 2, T) - 0.5) < 1e-9)
	assert(ScrapLoopMath.BarrierRepulseCharge(T * 5, T) == 1)
	assert(ScrapLoopMath.BarrierRepulseCharge(-1, T) == 0)
end)

test("repulse spec: tap = min, full = max, grows in between", function()
	local rMin, rMax = Config.BARRIER_REPULSE_RADIUS_MIN, Config.BARRIER_REPULSE_RADIUS_MAX
	local pMin, pMax = Config.BARRIER_REPULSE_PIECES_MIN, Config.BARRIER_REPULSE_PIECES_MAX
	local r0, p0 = ScrapLoopMath.BarrierRepulseSpec(0, rMin, rMax, pMin, pMax)
	local r1, p1 = ScrapLoopMath.BarrierRepulseSpec(1, rMin, rMax, pMin, pMax)
	local rh, ph = ScrapLoopMath.BarrierRepulseSpec(0.5, rMin, rMax, pMin, pMax)
	assert(r0 == rMin and p0 == pMin)
	assert(r1 == rMax and p1 == pMax)
	assert(rh > r0 and rh < r1 and ph > p0 and ph < p1)
	local rOver = ScrapLoopMath.BarrierRepulseSpec(9, rMin, rMax, pMin, pMax)
	assert(rOver == rMax)
end)

test("held piece is crushed only after the crush time", function()
	local T = Config.BARRIER_HOLD_CRUSH_TIME
	assert(not ScrapLoopMath.BarrierShouldCrush(10, 10 + T - 0.01, T))
	assert(ScrapLoopMath.BarrierShouldCrush(10, 10 + T, T))
end)

test("hold cap is a sane positive number", function()
	assert(Config.BARRIER_HOLD_MAX >= 1 and Config.BARRIER_HOLD_MAX <= 40)
end)

test("junk rain: only deep in the yard, at the roll chance", function()
	local minD, chance = Config.JUNK_RAIN_MIN_DIST, Config.JUNK_RAIN_CHANCE
	assert(not ScrapLoopMath.JunkRainHits(minD - 1, minD, 0, chance)) -- near the hub: never
	assert(ScrapLoopMath.JunkRainHits(minD, minD, chance - 0.01, chance))
	assert(not ScrapLoopMath.JunkRainHits(minD + 50, minD, chance, chance))
end)

test("rained junk falls far enough to hurt", function()
	assert(Config.JUNK_RAIN_HEIGHT > Config.COLLAPSE_DAMAGE_MIN_FALL)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d Barrier test(s) failed", failed))
end
