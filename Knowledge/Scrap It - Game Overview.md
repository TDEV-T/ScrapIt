---
tags: [scrapit, overview]
source: src/ (read 2026-12-05)
---
# Scrap It - Game Overview

First-person junkyard game. The player punches trash, collects scrap, feeds a compactor, and stacks the cubes it makes on a delivery grid for cash.

## Core loop
1. **Punch trash mounds** (`PunchController` client raycast, hold-left-click or `F`, `TrashService` validates). Pad-based spawning (`TrashSpawns`) is disabled; trash spawns as a wide continuous low-poly landfill sprawl (`YardSprawl_West`, `YardSprawl_South`, `YardSprawl_East`, `YardSprawl_DockWest` in `TrashZone`, plus all 52 `ScrapPile` mounds in `Wasteland.LowPolyField.Piles`). `LP_*` pieces scale across Light (`2 HP`, `1–2` drops), Medium (`3–4 HP`, `1–3` drops), and Heavy (`5–6 HP`, `2–5` drops) so Power upgrades feel rewarding. Hitting pieces triggers bouncy jelly squash-and-stretch (`reactTrashTarget`), pastel starburst & confetti particles, expanding shockwave rings (`spawnCuteShockRing`), floating 8-bit popups (`BONK!`, `POW!`, `POP!`, `COMBO xN!`), dynamic Power-tiered glove swing trails, and real punch impact + crunchy break pop SFX (`SfxPlayer`).
2. **Pick up candy scrap** by looking at it, holding **`E`** to vacuum nearby scrap (`collectNearbyScrap`, radius `>= 14` studs), or passive Auto-Magnet Lv.2+ (`GrabController`, `ScrapService` pastel candy scrap tokens + warm outline highlight, synced via `workspace:GetServerTimeNow()`, streak-climbing `PickupScrap` chime). Cap: `MAX_SCRAP = 15`. Scrap despawns after 120 s.
3. **Throw scrap** into the compactor hopper (`ThrowScrap` SFX, auto-aim within 26 studs, `0.22 s` feed cadence). Strict quota **10 scrap per cube** (`CompactorFeed` SFX), locked whenever `CompactorState == "Compacting"` or full (`CompactorService` + `ScrapService` keep unaccepted scrap safely in bag).
4. **Compactor** (`CompactorService`) slams for 2.2 s (`CompactorSlam` SFX + `0.35 s` hopper steam burst) and ejects a `TrashCube` (`CubeEject` SFX) before unlocking for the next batch.
5. **Carry cubes** (starting max 6, `PickupCube` SFX) to `CubeDeliveryStation`, place on a 4x4 grid (`GridPlace` SFX) that stacks layer by layer. Base reward `$25` per cube (`CashEarned` SFX + floating `+$` popup & ring).
6. **Upgrades (`UpgradeService` + `UpgradeConfig`)**: Press `[U]`, click `[U] UPGRADES` on HUD, or interact with `PowerDock` (`LED`) to open the Retro CRT Upgrade Bay (`> SYS // POWER_DOCK_UPGRADES`). 6 balanced progression tracks tuned for rapid early dopamine (`$20–$45` first steps, scaling into AOE & Auto-Magnet): **Power** (`1→26 DMG` + Shockwave Cleave from Lv.3), **ScrapBag** (`15→250` cap), **CubeRack** (`6→45` cubes), **Magnet** (`7–36m` Auto-Vacuum at Lv.2+), **Turbo** (`16→34` walkspeed + `0.25→0.11s` punch), and **Crusher** (`$25→$210`/cube + `2.2→0.48s` compact speed).

## Code map
| File | Role |
|---|---|
| `src/ReplicatedStorage/Shared/Config.luau` | Every tunable |
| `src/ReplicatedStorage/Shared/Remotes.luau` | RemoteEvents, created by server |
| `src/ReplicatedStorage/Shared/RetroTheme.luau` | Single-source Amber 8-bit CRT palette, fonts & panel builders |
| `src/ReplicatedStorage/Shared/SoundBank.luau` | Verified Creator Store Simulator SFX & Sunset Chill BGM catalog (22 roles: ASMR pops, coin chimes, fanfare & lo-fi BGM) |
| `src/ReplicatedStorage/Shared/TrashTypes.luau` | Trash definitions + `LP_*` piece HP/drop specs (`GetPieceSpec`) |
| `src/ReplicatedStorage/Shared/UpgradeConfig.luau` | Balanced 6-track upgrade curves, prices & `GetPlayerStats` |
| `src/ServerScriptService/Server/TrashService.luau` | Spawns giant yard mounds in `TrashZone`, registers `LowPolyField.Piles`, validates per-piece punches, AOE cleave & respawns |
| `src/ServerScriptService/Server/ScrapService.luau` | Scrap drops, pickup/throw validation & upgraded bag/magnet caps |
| `src/ServerScriptService/Server/CompactorService.luau` | Compactor state machine, cube spawn, grid & upgraded speed/cash reward |
| `src/ServerScriptService/Server/UpgradeService.luau` | Server-authoritative upgrade purchases, speed & stat enforcement |
| `src/ServerScriptService/Server/YardDecorService.luau` | Binds bobbing/kaomoji/star animations to Studio-placed `workspace.YardDecor` (built via MCP, zero procedural prop spawning) |
| `src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau` | Sunny WALL-E Day/Sunset/Cobalt-Twilight lighting (`+0.10` Sat, `0.15` haze) & soft breeze |
| `src/StarterPlayer/StarterPlayerScripts/Client/BoxingAnimData.luau` | Baked 30fps bone samples (`FPS_Boxing_Jab_L/R`, combo) |
| `src/StarterPlayer/StarterPlayerScripts/Client/FirstPersonView.luau` | `MechArms_Boxing` viewmodel, shake-free camera, footsteps & landing SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/GrabController.luau` | Hold-[E] nearby sweep vacuum, look-to-interact, bag-full warn, Retro `+$` popup & SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/HUDController.luau` | 8-bit Retro CRT HUD (`RetroTheme` pixel icons), bottom-right `/ INVENTORY:`, Upgrade Bay, `HitMarker` & steam |
| `src/StarterPlayer/StarterPlayerScripts/Client/PunchController.luau` | Hit validation sync (`65 ms`), cute bouncy pop VFX, cartoon popups, target squash & shards |
| `src/StarterPlayer/StarterPlayerScripts/Client/SfxPlayer.luau` | Simulator audio mixer under `SoundService` (`SimLimiter` Compressor + `WarmMixEQ`, per-role cooldowns & `[M]` Chill BGM toggle) |

## Workspace contract (built in Studio, not in Rojo)
`TrashZone`, `ScrapDrops`, `Wasteland.LowPolyField.Piles`, `YardDecor` (`ScrappyMascotBot`, `HubPlazaFloor`, 10 `WallECubeTowers`, `SignJunk`, `SignCrush`, `SignSell`, `LanternPosts`, `ZoneStars` — placed in Studio via MCP without planters/trees), `Compactor` (`HopperZone`, crusher, eject point), `CubeDeliveryStation` (`PlatformBase`, `GridScreen`), plus `ReplicatedStorage.MechArms_Boxing` (first-person arm/glove model). Legacy `TrashSpawns` pads are hidden at runtime. Rename any active container and its service silently does nothing.

## Current look
World mounds and landmarks follow [[Low Poly Art Direction]] (`Wasteland.LowPolyField` & `Ruins` flat-shaded low-poly `MeshPart`s sharing palette textures `105954178265295` / `121264454657626`, `PowerDock.Pad`), paired with bright golden dusty-mist Day/Night lighting and night worklights (`AtmosphereController.luau`, [[Realistic Lighting]]). Screen HUD and world terminals (`Compactor.StatusScreen`, `CubeDeliveryStation.GridScreen`) follow [[Retro CRT UI Direction]] (bottom-right `/ INVENTORY:` pixel-icon dock, Upgrade Bay icons, amber CRT scanlines, `Arcade`/`Code` fonts). First-person arms use `ReplicatedStorage.MechArms_Boxing` (`assets/MechArms_Modular.blend`, [[skills/roblox-3d-model/SKILL|roblox-3d-model]], `mech-arm-modeling` skill) with graded crimson leather texture (`assets/BoxingGlove_Albedo_v2.png` -> `rbxassetid://74339582778251`, `Enum.Material.Leather`) tuned to prevent Bloom overexposure.

## Known gaps
- Server keeps cash on attributes only; no DataStore seen.
- Cube grid is one shared station; no per-player plot.
- See [[Realism Art Direction]] for the visual upgrade plan.
