---
tags: [scrapit, overview]
source: src/ (read 2026-12-05)
---
# Scrap It - Game Overview

First-person junkyard game. The player punches trash, collects scrap, feeds a compactor, and stacks the cubes it makes on a delivery grid for cash.

## Core loop
1. **Punch trash mounds** (`PunchController` client raycast, hold-left-click or `F`, `TrashService` validates). Pad-based spawning (`TrashSpawns`) is disabled; trash spawns as giant low-poly junk swarms (`YardScrapMound_1..3` in `TrashZone` plus all 52 `ScrapPile` mounds in `Wasteland.LowPolyField.Piles`). Players break individual `LP_*` pieces (1–3 HP, 1–3 scrap drops from `TrashTypes.GetPieceSpec`), with 3-hit L/R/Heavy Finisher combo, 3-layer impact VFX (`ClientVFXPool`), piece squash/stretch & color-matched debris shards, `HitMarker` pop, and impact SFX (`SfxPlayer`). Broken pieces replenish safely after 24 s (or accelerated full-mound refresh at 85% cleared in yard mounds).
2. **Pick up scrap** by looking at it (`GrabController`, magnet pickup + streak pitch-ramp `PickupScrap` SFX, `BagFull` buzzer + toast at cap). Cap: `MAX_SCRAP = 15`. Scrap despawns after 120 s.
3. **Throw scrap** into the compactor hopper (`ThrowScrap` SFX, auto-aim within 26 studs). Capacity 5 scrap per cube (`CompactorFeed` SFX).
4. **Compactor** (`CompactorService`) slams for 2.2 s (`CompactorSlam` SFX + `0.35 s` hopper steam burst) and ejects a `TrashCube` (`CubeEject` SFX).
5. **Carry cubes** (max 6, `PickupCube` SFX) to `CubeDeliveryStation`, place on a 4x4 grid (`GridPlace` SFX) that stacks layer by layer. Reward 25 per cube (`CashEarned` SFX + floating `+$25` popup & ring).

## Code map
| File | Role |
|---|---|
| `src/ReplicatedStorage/Shared/Config.luau` | Every tunable |
| `src/ReplicatedStorage/Shared/Remotes.luau` | RemoteEvents, created by server |
| `src/ReplicatedStorage/Shared/RetroTheme.luau` | Single-source Amber 8-bit CRT palette, fonts & panel builders |
| `src/ReplicatedStorage/Shared/SoundBank.luau` | Verified Creator Store SFX catalog (18 roles) |
| `src/ReplicatedStorage/Shared/TrashTypes.luau` | Trash definitions + `LP_*` piece HP/drop specs (`GetPieceSpec`) |
| `src/ServerScriptService/Server/TrashService.luau` | Spawns giant yard mounds in `TrashZone`, registers `LowPolyField.Piles`, validates per-piece punches & respawns |
| `src/ServerScriptService/Server/ScrapService.luau` | Scrap drops, pickup/throw validation |
| `src/ServerScriptService/Server/CompactorService.luau` | Compactor state machine, cube spawn, grid |
| `src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau` | Client atmosphere & dust visuals |
| `src/StarterPlayer/StarterPlayerScripts/Client/BoxingAnimData.luau` | Baked 30fps bone samples (`FPS_Boxing_Jab_L/R`, combo) |
| `src/StarterPlayer/StarterPlayerScripts/Client/FirstPersonView.luau` | `MechArms_Boxing` viewmodel, shake-free camera, footsteps & landing SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/GrabController.luau` | Look-to-interact, hold punch/feed, bag-full warn, Retro `+$` popup & SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/HUDController.luau` | 8-bit Retro CRT HUD (`RetroTheme`), segmented pixel bars, scanlines, `HitMarker`, compactor steam & SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/PunchController.luau` | Hit validation sync (`65 ms`), 3-layer pooled VFX, target squash & shards |
| `src/StarterPlayer/StarterPlayerScripts/Client/SfxPlayer.luau` | Client SFX voice pool under `SoundService.ScrapItSFX` |

## Workspace contract (built in Studio, not in Rojo)
`TrashZone`, `ScrapDrops`, `Wasteland.LowPolyField.Piles`, `Compactor` (`HopperZone`, crusher, eject point), `CubeDeliveryStation` (`PlatformBase`, `GridScreen`), plus `ReplicatedStorage.MechArms_Boxing` (first-person arm/glove model). Legacy `TrashSpawns` pads are hidden at runtime. Rename any active container and its service silently does nothing.

## Current look
World mounds and landmarks follow [[Low Poly Art Direction]] (`Wasteland.LowPolyField` & `Ruins` flat-shaded low-poly `MeshPart`s sharing palette textures `105954178265295` / `121264454657626`, `PowerDock.Pad`), paired with warm post-apocalyptic `Lighting` (`BloomEffect`, `ColorCorrectionEffect`, `SunRaysEffect`, `Atmosphere`, `DepthOfFieldEffect`). Screen HUD and world terminals (`Compactor.StatusScreen`, `CubeDeliveryStation.GridScreen`) follow [[Retro CRT UI Direction]] (amber phosphor CRT glass, scanlines, segmented block meters, `Arcade`/`Code` fonts). First-person arms use `ReplicatedStorage.MechArms_Boxing` (`assets/MechArms_Modular.blend`, [[skills/roblox-3d-model/SKILL|roblox-3d-model]], `mech-arm-modeling` skill) with graded crimson leather texture (`assets/BoxingGlove_Albedo_v2.png` -> `rbxassetid://74339582778251`, `Enum.Material.Leather`) tuned to prevent Bloom overexposure.

## Known gaps
- Server keeps cash on attributes only; no DataStore seen.
- Cube grid is one shared station; no per-player plot.
- See [[Realism Art Direction]] for the visual upgrade plan.
