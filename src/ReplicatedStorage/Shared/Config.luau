--!strict

local Config = {
	-- First-person punch combat
	PUNCH_RANGE = 8.5,

	-- Gojo Hollow Purple cast timing
	HOLLOW_PURPLE_CHARGE = 0.23,
	HOLLOW_PURPLE_START_OFFSET = 2.8,

	-- Fighter SCRAP BARRAGE (hold [F]; server owns duration/cooldown)
	BARRAGE_MAX_DURATION = 3.0,
	BARRAGE_COOLDOWN = 8.0,

	-- Void SCRAP SINGULARITY (tap [F]: throw a black hole at the aim point)
	VOID_RANGE = 40,
	VOID_DURATION = 5.0,
	VOID_PULL_RADIUS = 32,
	VOID_PULL_INTERVAL = 0.25,
	VOID_MAX_PIECES = 40,
	VOID_BLAST_RADIUS = 12,
	VOID_PLAYER_PULL_RADIUS = 36, -- players inside feel the pull (no damage)
	VOID_PLAYER_PULL_SPEED = 18, -- studs/s at the core, falls off to 0 at the edge
	VOID_BLAST_KNOCKBACK = 70, -- collapse throws nearby players outward
	VOID_COOLDOWN = 15.0,
	VOID_POWER_COST = 15,
	VOID_FX_THROW_TIME = 0.4,
	VOID_FX_NEAR_RADIUS = 40,

	-- Barrier NULL FIELD ([R] toggle): falling/collapsing trash stops at the field shell
	BARRIER_FIELD_RADIUS = 8,
	BARRIER_FIELD_DRAIN = 1.5, -- power per second while on
	BARRIER_FIELD_MIN_POWER = 1, -- can't switch on below this
	BARRIER_FIELD_RECHECK_MOVE = 2, -- studs moved before held trash is re-checked (lets it fall when you walk away)
	BARRIER_FIELD_TOGGLE_GAP = 0.3, -- seconds between toggles (anti-spam)
	BARRIER_HOLD_MAX = 14, -- pieces one field can hold; more fall through (caster is still immune)
	BARRIER_HOLD_CRUSH_TIME = 4, -- seconds held before a piece is crushed into scrap
	BARRIER_RELEASE_DAMAGE = 1e6, -- switching the field off blasts every held piece into scrap
	-- Barrier REPULSE ([F], the class skill key): breaks trash around you into scrap, never pushes players
	BARRIER_REPULSE_CHARGE_TIME = 1.5, -- hold [F] this long for a full charge
	BARRIER_REPULSE_RADIUS_MIN = 12, -- tap
	BARRIER_REPULSE_RADIUS_MAX = 28, -- full charge
	BARRIER_REPULSE_PIECES_MIN = 20,
	BARRIER_REPULSE_PIECES_MAX = 60,
	BARRIER_SHRAPNEL_RADIUS = 7, -- full charge: every held piece explodes and breaks junk around it
	BARRIER_SHRAPNEL_MAX = 10, -- held pieces that get a shrapnel blast (server cost cap)
	BARRIER_REPULSE_COOLDOWN = 12,
	BARRIER_REPULSE_POWER_COST = 12,
	BARRIER_REPULSE_DAMAGE = 1e6, -- breaks every piece it reaches
	BARRIER_FX_NEAR_RADIUS = 60, -- clients farther than this skip the blast sound

	-- Player vs player punch: knockback only, never damage
	PVP_KNOCKBACK = 38,
	PVP_KNOCKBACK_UP = 22,
	PVP_PUNCH_COOLDOWN = 0.35,

	-- DEV flags: only honoured inside Studio (RunService:IsStudio), so a forgotten flag can't reach live players
	DEV_ABILITY_ALWAYS_ON = false, -- enable only for a targeted Studio skill test
	DEV_FORCE_CLASS = "Blackhole" :: string?, -- Set nil to use the saved class.
	DEV_FORCE_STARTING_CASH = 100000 :: number?, -- Exact Cash on join. Set nil to use the saved balance.
	DEV_CLASS_CYCLE_KEY = Enum.KeyCode.RightBracket, -- Studio only: press "]" to equip the next class
	DEV_ABILITY_COOLDOWN = nil :: number?, -- use each class's normal cooldown
	BARRAGE_DAMAGE_MULT = 0.35,
	BARRAGE_WALK_MULT = 0.5,
	BARRAGE_POWER_DRAIN = 2.0,
	BARRAGE_FINISHER_MULT = 3.0, -- closing heavy punch = 3x normal punch damage
	BARRAGE_FINISHER_RADIUS = 10,
	-- Barrage juice (client feel only)
	BARRAGE_FX_OPEN_HITSTOP = 0.08,
	BARRAGE_FX_HIT_HITSTOP = 0.015,
	BARRAGE_FX_FINISH_HITSTOP = 0.12,
	BARRAGE_FX_FOV_KICK = -8,
	BARRAGE_FX_FINISH_SHAKE = 0.035, -- radians
	BARRAGE_FX_FINISH_SHAKE_TIME = 0.25,
	BARRAGE_FX_SHOCK_RADIUS = 12,
	BARRAGE_FX_MAX_PARTS = 40,
	PUNCH_RADIUS = 1.4,
	PUNCH_COOLDOWN = 0.40,
	PUNCH_DAMAGE = 1,
	CUBE_PUNCH_IMPULSE = 55,

	-- Look-to-interact pickup
	INTERACT_RANGE = 14,
	SCRAP_PICKUP_RADIUS = 6,
	SCRAP_PICKUP_TOLERANCE = 2,
	INTERACT_RADIUS = 1.6,
	MAX_SCRAP = 15,
	MAX_CUBES = 6,
	SERVER_PICKUP_VALIDATE_RADIUS = 22,
	SCRAP_LIFETIME = 120,
	TRASH_RESPAWN_DELAY = 5,

	-- Robot battery: drains off the PowerDock during an active run, death at 0
	POWER_MAX = 100,
	POWER_DRAIN_PER_SEC = 1.0,
	POWER_CHARGE_PER_SEC = 35,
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
	YARD_TRASH_SIZE_MULTIPLIER = 1.10,
	YARD_EXTRA_PEAK_LAYERS = 10,
	YARD_PEAK_LAYER_MIN_TARGET = 52,
	YARD_PEAK_LAYER_SINK = 1.0, -- 1 = extra peak pieces rest on top (taller, looser, collapses more); 0.5 = half buried
	YARD_FULL_HEIGHT_ROUND1 = false, -- true: round 1 also gets the dense base layers (about 2x pieces)
	YARD_COLLAPSE_MAX_CHECKS_PER_STEP = 55,
	YARD_COLLAPSE_TIME_BUDGET = 0.0015, -- Seconds of support checks and fall setup per server frame
	YARD_COLLAPSE_MAX_ACTIVE_FALLS = 12,
	YARD_MAX_BATCH_SCRAP_PARTS = 24,
	YARD_MAX_BATCH_VFX_SAMPLES = 10,
	MATCH_SPAWN_TIME = 2.5,
	MATCH_AUTO_HIGHLIGHT_REMAINING = 24,
	YARD_CLEAR_MILESTONES = {
		{ Fraction = 0.25, Cash = 90 },
		{ Fraction = 0.50, Cash = 200 },
		{ Fraction = 0.75, Cash = 400 },
		{ Fraction = 0.90, Cash = 700 },
	},
	RETURN_TO_LOBBY_DELAY = 15,
	COLLAPSE_GRAVITY_DURATION_MIN = 0.16,
	COLLAPSE_GRAVITY_DURATION_MAX = 0.44,
	COLLAPSE_SUPPORT_WIDTH = 0.3, -- fraction of a piece's width that must have support under it (was 0.58: almost nothing ever fell)
	-- Falling/collapsing trash hurts players under it (server-checked; an open Barrier NULL FIELD blocks it)
	COLLAPSE_DAMAGE_MIN_FALL = 3, -- studs; shorter drops do nothing
	COLLAPSE_DAMAGE_BASE = 8,
	COLLAPSE_DAMAGE_PER_STUD = 1.5, -- extra damage per stud fallen past the minimum
	COLLAPSE_DAMAGE_MAX = 40,
	COLLAPSE_DAMAGE_COOLDOWN = 0.6, -- seconds a player is safe after a hit (one pile = one hit)
	COLLAPSE_HIT_PADDING = 1.5, -- studs added around the piece footprint
	-- Junk rain: during an active shift, junk falls on players deep in the yard (warning ring first)
	JUNK_RAIN_INTERVAL = 7, -- seconds between rolls
	JUNK_RAIN_CHANCE = 0.40, -- chance per roll, per player in the deep yard
	JUNK_RAIN_MIN_DIST = 70, -- studs from the yard centre (hub) before junk can fall on you
	JUNK_RAIN_SPREAD = 4, -- studs around the player where it lands
	JUNK_RAIN_HEIGHT = 30, -- studs above the pile it drops from
	JUNK_RAIN_WARN_TIME = 1.4, -- seconds the warning ring shows before the drop
	JUNK_RAIN_WARN_RADIUS = 4,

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
	COMPACT_DURATION = 2.0,
	CUBE_EJECT_SPEED = 24,
	BLACKHOLE_MAX_PHYSICAL_CUBES = 8,

	-- Deposit Machine & 2x2 Stacking Grid
	GRID_COLS = 2,
	GRID_ROWS = 2,
	GRID_CELL_SPACING = 3.92,
	GRID_CELL_SPACING_X = 4.14,
	GRID_CELL_SPACING_Z = 3.71,
	PLACED_CUBE_SIZE = 2.2,
	TRASH_CUBE_SIZE = 2.2,
	GOLDEN_CUBE_SIZE = 2.4,
	HYBRID_CUBE_SIZE = 2.55,
	GRID_INTERACT_DISTANCE = 20,
	CUBE_REWARD = 45,

	-- Companion ScrapBot Ability (up to 3 bots per player; upgrades in Ability tab)
	BOT_MAX_COUNT = 3,
	BOT_HOVER_HEIGHT = 0.45,
	BOT_TURN_SPEED = 7.5,
	BOT_YARD_CENTER = Vector3.new(-6, 0, -22),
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
