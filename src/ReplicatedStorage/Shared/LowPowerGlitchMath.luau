--!strict
-- Pure math helpers for near-death / low-power CRT glitch severity and burst cadence.
-- Kept Instance-free so it can be unit-tested headlessly with Lune.

local LowPowerGlitchMath = {}

function LowPowerGlitchMath.ComputeSeverity(
	powerRatio: number,
	healthRatio: number,
	isCharging: boolean,
	isAlive: boolean,
	startRatio: number,
	criticalRatio: number
): number
	if not isAlive then
		return 0
	end

	local clampedHealth = math.clamp(healthRatio, 0, 1)
	local effectiveRatio = if isCharging
		then clampedHealth
		else math.min(math.clamp(powerRatio, 0, 1), clampedHealth)

	if effectiveRatio > startRatio then
		return 0
	end

	local span = math.max(0.001, startRatio - criticalRatio)
	local t = math.clamp((startRatio - effectiveRatio) / span, 0, 1)
	-- Start gently at 0.15 on threshold entry so the warning reads cleanly without jarring the player
	return 0.15 + 0.85 * t
end

function LowPowerGlitchMath.ComputeBurstInterval(severity: number, minInterval: number, maxInterval: number): number
	local s = math.clamp(severity, 0, 1)
	local lo = math.min(minInterval, maxInterval)
	local hi = math.max(minInterval, maxInterval)
	return hi - (hi - lo) * s
end

return LowPowerGlitchMath
