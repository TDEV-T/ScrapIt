--!strict

local Config = {
	-- First-person punch combat
	PUNCH_RANGE = 8.5,
	PUNCH_RADIUS = 1.4,
	PUNCH_COOLDOWN = 0.25,
	PUNCH_DAMAGE = 1,
	CUBE_PUNCH_IMPULSE = 55,

	-- Look-to-interact pickup
	INTERACT_RANGE = 14,
	INTERACT_RADIUS = 1.6,
	MAX_SCRAP = 15,
	MAX_CUBES = 6,
	SERVER_PICKUP_VALIDATE_RADIUS = 22,
	SCRAP_LIFETIME = 120,
	TRASH_RESPAWN_DELAY = 5,

	-- Robot battery: drains off the PowerDock during an active run, death at 0
	POWER_MAX = 100,
	POWER_DRAIN_PER_SEC = 100 / 60,
	POWER_CHARGE_PER_SEC = 25,
	LOW_POWER_GLITCH = {
		START_RATIO = 0.30,
		CRITICAL_RATIO = 0.12,
		BURST_INTERVAL_MAX = 2.1,
		BURST_INTERVAL_MIN = 0.85,
		BURST_DURATION = 0.11,
		MIN_BURST_GAP = 0.70,
		MAX_EDGE_ALPHA = 0.68,
		MIN_EDGE_ALPHA = 0.88,
		MAX_DESATURATION = -0.14,
		MAX_SLICE_JITTER_PX = 16,
	},

	-- Compact Junkyard Tall-Pile Match (400x400 Boundary inner bounds)
	YARD_MIN_X = -194,
	YARD_MAX_X = 194,
	YARD_MIN_Z = -203,
	YARD_MAX_Z = 185,
	YARD_GRID_CELL_SIZE = 20,
	YARD_COLLAPSE_MAX_CHECKS_PER_STEP = 55,
	YARD_MAX_BATCH_SCRAP_PARTS = 24,
	YARD_MAX_BATCH_VFX_SAMPLES = 10,
	MATCH_DURATION = 300,
	MATCH_SPAWN_TIME = 2.5,
	MATCH_AUTO_HIGHLIGHT_REMAINING = 8,
	COLLAPSE_GRAVITY_DURATION_MIN = 0.16,
	COLLAPSE_GRAVITY_DURATION_MAX = 0.44,

	-- Sunny WALL-E Toy-Box Atmosphere (Starts in crisp sunny daylight, cycles gently through sunset & cobalt twilight)
	DAY_CYCLE_SECONDS = 360,
	START_CLOCK_TIME = 13.0,
	WEATHER_CYCLE_SECONDS = 150,

	-- Throwing & Compactor
	THROW_COOLDOWN = 0.16,
	THROW_SPEED = 58,
	THROW_UPWARD_BOOST = 14,
	AUTO_AIM_COMPACTOR_DISTANCE = 12.0,
	COMPACTOR_FRONT_DOT = 0.2,
	COMPACTOR_CAPACITY = 10,
	COMPACT_DURATION = 2.2,
	CUBE_EJECT_SPEED = 24,

	-- Deposit Machine & 2x2 Stacking Grid
	GRID_COLS = 2,
	GRID_ROWS = 2,
	GRID_CELL_SPACING = 4.15,
	PLACED_CUBE_SIZE = 3.0,
	GRID_INTERACT_DISTANCE = 20,
	CUBE_REWARD = 25,

	-- Companion ScrapBot Ability (up to 3 bots per player; upgrades in Ability tab)
	BOT_MAX_COUNT = 3,
	BOT_PREVIEW_SPAWN_FREE = false,
	BOT_BASE_SPEED = 12,
	BOT_BASE_POWER = 1,
	BOT_HOVER_HEIGHT = 0.45,
	BOT_TURN_SPEED = 7.5,
	BOT_YARD_CENTER = Vector3.new(-6, 0, -22),
	BOT_WANDER_RADIUS = 36,
	BOT_DEFAULT_FACE_IMAGE = "rbxassetid://120056176364702",

	-- Overdrive & Risk-Reward tuning
	OVERDRIVE_WALK_SPEED_BONUS = 4.5,
	OVERDRIVE_COOLDOWN_MULT = 0.80,
	DEEP_YARD_DISTANCE = 95,
	LOW_POWER_RISK_RATIO = 0.45,

	-- Audio Mix & Category Multipliers (default balance; live-adjustable via Audio Config UI)
	AUDIO = {
		Master = 1.0,
		BGM = 1.0,
		Ambience = 1.0,
		SFX = 1.0,
		PunchHit = 0.80,
		Break = 1.0,
		Pickup = 1.15,
		Compactor = 1.0,
		UI = 1.0,
		Movement = 1.0,
	},
}

function Config.IsAtCompactorFront(worldPos: Vector3, hopper: BasePart): boolean
	local flatOffset = Vector3.new(worldPos.X - hopper.Position.X, 0, worldPos.Z - hopper.Position.Z)
	local dist = flatOffset.Magnitude
	if dist > Config.AUTO_AIM_COMPACTOR_DISTANCE then
		return false
	end
	if dist < 0.25 then
		return true
	end
	local frontVec = Vector3.new(hopper.CFrame.LookVector.X, 0, hopper.CFrame.LookVector.Z)
	if frontVec.Magnitude < 0.01 then
		return true
	end
	return flatOffset.Unit:Dot(frontVec.Unit) >= Config.COMPACTOR_FRONT_DOT
end

return Config
