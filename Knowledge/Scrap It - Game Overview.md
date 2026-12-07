---
tags: [scrapit, overview]
source: src/ (read 2026-12-05)
---
# Scrap It - Game Overview

First-person junkyard game. The player punches trash, collects scrap, feeds a compactor, and stacks the cubes it makes on a delivery grid for cash.

## Core loop
1. **Punch trash mounds** (`PunchController` client raycast, hold-left-click or `F`, `TrashService` validates). Pad-based spawning (`TrashSpawns`) is disabled; `TrashService.SpawnFullYardMountains()` packs the entire 400×400 invisible `Boundary` yard with 5 dominant organic peaks (`MOUNTAIN_PEAKS`), slope-aligned `LP_*` strata, and regional biomes (`CarGraveyard`, `Industrial`, `MetalStrata`), anchored immediately with a 20-stud spatial grid, budgeted collapse (`YARD_COLLAPSE_MAX_CHECKS_PER_STEP`), and batched AOE sweep APIs (`DamageArea`, `DamageBox`, `TrashBatchDamaged`, `ScrapService.SpawnBatchBurst`). Hitting pieces triggers bouncy jelly squash-and-stretch (`reactTrashTarget`), pastel starburst & confetti particles, expanding shockwave rings (`spawnCuteShockRing`), floating 8-bit popups (`BONK!`, `POW!`, `POP!`, `COMBO xN!`), dynamic Power-tiered glove swing trails, and real punch impact + crunchy break pop SFX (`SfxPlayer`).
2. **Pick up candy scrap** by looking at it, holding **`E`** to vacuum nearby scrap (`collectNearbyScrap`, radius `>= 14` studs), or passive Auto-Magnet Lv.2+ (`GrabController`, `ScrapService` pastel candy scrap tokens + warm outline highlight, synced via `workspace:GetServerTimeNow()`, streak-climbing `PickupScrap` chime). Cap: `MAX_SCRAP = 15`. Scrap despawns after 120 s.
3. **Throw scrap** into the compactor hopper (`ThrowScrap` SFX, auto-aim within 12 studs, `0.10–0.11 s` fast bulk feed cadence starting at `5x` per tick). Strict quota **10 scrap per cube** (`CompactorFeed` SFX), locked whenever `CompactorState == "Compacting"` or full (`CompactorService` + `ScrapService` keep unaccepted scrap safely in bag).
4. **Compactor** (`CompactorService`) slams for `2.2 s -> 0.42 s` (`CompactorSlam` SFX + `0.35 s` hopper steam burst) and ejects a `TrashCube` (`CubeEject` SFX, with `DoubleCrush` twin-cube chance and `MutateBoost` multiplier) before unlocking for the next batch.
5. **Carry cubes** (starting max 6, `PickupCube` SFX) to `CubeDeliveryStation`, place on a 2x2 grid (`GridPlace` SFX) that stacks layer by layer. Base reward `$25` per cube (`CashEarned` SFX + floating `+$` popup & ring).
6. **Upgrades (`UpgradeService` + `UpgradeConfig`)**: Press `[U]`, tap `SHOP`/`UPGRADE` on HUD, or interact with `PowerDock` (`LED`) to open the Shop (`> SYS // POWER_DOCK_UPGRADES`) with 6 icon-led tabs (`PLAYER`, `CRUSHER`, `BOTS`, `FISTS`, `CLASS`, `SCRAPDEX`): **Player** (`Power`, `ScrapBag`, `CubeRack`, `Magnet`, `Turbo`, `Battery`, `PowerSaver`), **Compactor** (`Crusher` `$25->$310` & `2.2->0.42s`, `HopperFeed` `5x->30x` + Lv.2 Auto-Feed, `DoubleCrush` `0%->70%` twin cube, `MutateBoost` `+0%->+100%` mut value), and **ScrapBots** (`BotUnit` up to 3 bots, `BotPower` `8->80` cargo + `2->22` DMG with overhead `BotCargoBillboard` & `5x` batch feeding, `BotSpeed` `16->45` SPD).

## Code map
| File | Role |
|---|---|
| `src/ReplicatedStorage/Shared/Config.luau` | Every tunable, including `Config.AUDIO` mix defaults and `LOW_POWER_GLITCH` |
| `src/ReplicatedStorage/Shared/LowPowerGlitchMath.luau` | Pure near-death/low-power severity & burst cadence math |
| `src/ReplicatedStorage/Shared/Remotes.luau` | RemoteEvents, created by server |
| `src/ReplicatedStorage/Shared/RetroTheme.luau` | Single-source Amber 8-bit CRT palette, fonts & panel builders |
| `src/ReplicatedStorage/Shared/SoundBank.luau` | Studio-verified Creator Store SFX, Dusty Wind BGM & Ambience catalog (single source of IDs, `Category`-tagged) |
| `src/ReplicatedStorage/Shared/TrashTypes.luau` | Trash definitions + `LP_*` piece HP/drop specs (`GetPieceSpec`) |
| `src/ReplicatedStorage/Shared/UpgradeConfig.luau` | Balanced 6-track upgrade curves, prices & `GetPlayerStats` |
| `src/ServerScriptService/Server/TrashService.luau` | Spawns full-yard 400×400 organic trash mountains in `TrashZone`, maintains 2D spatial grid, validates punches/AOE (`DamageArea`/`DamageBox`), and runs budgeted collapse |
| `src/ServerScriptService/Server/ScrapService.luau` | Scrap drops, pickup/throw validation & upgraded bag/magnet caps |
| `src/ServerScriptService/Server/CompactorService.luau` | Compactor state machine, cube spawn, grid & upgraded speed/cash reward |
| `src/ServerScriptService/Server/UpgradeService.luau` | Server-authoritative upgrade purchases, speed & stat enforcement |
| `src/ServerScriptService/Server/YardDecorService.luau` | Binds bobbing/kaomoji/star animations to Studio-placed `workspace.YardDecor` (built via MCP, zero procedural prop spawning) |
| `src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau` | Sunny WALL-E Day/Sunset/Cobalt-Twilight lighting, golden dust emitters & layered dusty-wind soundscape (`SoundBank` + `ScrapItAmbienceGroup`) |
| `src/StarterPlayer/StarterPlayerScripts/Client/BoxingAnimData.luau` | Baked 30fps bone samples (`FPS_Boxing_Jab_L/R`, combo) |
| `src/StarterPlayer/StarterPlayerScripts/Client/FirstPersonView.luau` | `MechArms_Boxing` viewmodel, shake-free camera, footsteps & landing SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/GrabController.luau` | Hold-[E] nearby sweep vacuum, look-to-interact, bag-full warn, Retro `+$` popup & SFX |
| `src/StarterPlayer/StarterPlayerScripts/Client/HUDController.luau` | 8-bit Retro CRT HUD (`RetroTheme` pixel icons), bottom-right `/ INVENTORY:`, `[O] VOL` Audio Config modal, Upgrade Bay, Compactor progress audio, `HitMarker` & steam |
| `src/StarterPlayer/StarterPlayerScripts/Client/LowPowerGlitchController.luau` | Subtle edge-only Retro CRT screen glitch & desaturation when battery or HP drops `<= 30%` |
| `src/StarterPlayer/StarterPlayerScripts/Client/PunchController.luau` | Hit validation sync (`65 ms`), cute bouncy pop VFX, cartoon popups, target squash & shards |
| `src/StarterPlayer/StarterPlayerScripts/Client/SfxPlayer.luau` | 3-bus audio mixer (`ScrapItSFXGroup`, `ScrapItMusicGroup`, `ScrapItAmbienceGroup`), live `Config.AUDIO` gain API, `[M]` BGM toggle & spatial loop helper (see [[Audio Direction]]) |

## Workspace contract (built in Studio, not in Rojo)
`Boundary` (4 invisible, thick `CanCollide = true`, `CanQuery = false` containment walls around the 400×400 yard), `TrashZone`, `ScrapDrops`, `Wasteland.HorizonMountains` (static 360° distant landfill peaks & tilted crane/watchtower silhouettes outside `Boundary` using `RenderFidelity.Performance`), `Wasteland.Ruins`, `YardDecor` (`HubPlazaFloor`, `SignJunk`, `SignCrush`, `SignSell`), `Compactor` (`HopperZone`, crusher, eject point), `CubeDeliveryStation` (`PlatformBase`, `GridScreen`), `PowerDock`, `ExtractionZone`, plus `ReplicatedStorage.MechArms_Boxing` (first-person arm/glove model). Legacy `TrashSpawns` pads are hidden at runtime. Rename any active container and its service silently does nothing.

## Current look
Hub pads, `Baseplate` floor, `YardDecor`, `PowerDock`, `Compactor`, `CubeDeliveryStation`, and `ScrapBot` follow [[Toy-Box Stud Art Direction]] (B+ Hybrid: native `Plastic` + `SurfaceType.Studs` Toy-Box ground/trims, bright industrial palette, smooth `Neon`/metal contrast), while `TrashZone` (`LP_*`), `ScrapDrops`, `TrashCube`, and distant `Wasteland.HorizonMountains` & `Ruins` keep their original [[Low Poly Art Direction]] `MeshPart` models (with candy/mutation color tints) under bright sunny WALL-E Day/Sunset/Cobalt-Twilight lighting (`AtmosphereController.luau` synced via `DayCycleStart`, [[Realistic Lighting]]). Screen HUD and world terminals (`Compactor.StatusScreen`, `CubeDeliveryStation.GridScreen`) use `RetroTheme.luau`'s Toy-Brick / Toy-Arcade theme, paired with a warm lo-fi audio mix (`SoundBank.luau` + `SfxPlayer.luau`, [[Audio Direction]]). First-person arms use `ReplicatedStorage.MechArms_Boxing` (`assets/MechArms_Modular.blend`, [[skills/roblox-3d-model/SKILL|roblox-3d-model]], `mech-arm-modeling` skill) with graded crimson leather texture (`assets/BoxingGlove_Albedo_v2.png` -> `rbxassetid://74339582778251`, `Enum.Material.Leather`).

## Multi-Place Architecture (`universeId: 10781849163`)
- **Start Place — Lobby (`Scrap It!`, Place ID `85058233035590`, source in `lobby_src/`, synced via `lobby.project.json` port `4760`)**: Spacious `136×136` WALL-E golden-hour Junkyard Dispatch Yard (`workspace.LobbyWorld`, `JunkyardEnv` with shipping containers, wrecked cars, scrap mounds, barrels, tire stacks, overhead crane gantry, dusty motes, floodlight poles, and 360° enclosing `WastelandHorizon` junk mountain valley at `R = 92–178` + stacked cube towers + distant cranes under `Realistic Lighting`), `ClassStation` salvage rig (`[E]` at chest-height `PromptMount` or `[G]` global hotkey) for gacha-only rolling of classes (`Fighter`, `Blackhole`, `Gojo` with custom pixel portraits uploaded to `assets/icons/Class_*.png`, pity at 8/20 rolls, roulette preview reel, duplicate skill upgrades + `20`–`35` Scrap refund, direct purchase disabled), and 4 **`PartyPods` (`Pod_1..4` — `BAY_01`..`04`)** where a player presses `[E]` / clicks `INIT BAY` to host a room (`1–4P`, `ALL WELCOME` or `FRIENDS ONLY`, `PAUSE`, `LAUNCH!`) and friends walk inside the glowing frame (`GetPartBoundsInBox`) to join before saving DataStore and calling `TeleportService:TeleportAsync` with `ShouldReserveServer = true` to Ingame (`134226738632937`). Lobby UI (`ToyTheme.luau` + `LobbyHudController.client.luau`) follows [[Retro CRT UI Direction]] (8-bit Amber CRT `#100B05`, sharp corners, scanlines, pixel brackets, `PlayGlitchIn`).
- **Ingame Place (`Scrap It Ingame!`, Place ID `134226738632937`, source in `src/`)**: Main junkyard gameplay. At end of each shift (`MatchService.awardEndBonuses`), `ScrapLoopMath.ComputeEndLobbyScrap` awards `LobbyScrap` based on round & clear progress and saves immediately to `ScrapIt_PlayerData_v1` (with `DataStoreGetOptions.UseCache = false` on read across both places).

## Known gaps
- `PlayerDataService` already saves cash, upgrades, fists, classes, `LobbyScrap`, `ClassPity`, `ClassSkills`, and Scrapdex via DataStore (`ScrapIt_PlayerData_v1`).
- Remember to sync `src/` changes (`MatchService.luau`, `PlayerDataService.luau`, `ScrapLoopMath.luau`) into Studio place `134226738632937` and Publish both places for live cross-place teleportation.
- Cube grid (`CubeDeliveryStation`) is still one shared station; per-player tower plots are a planned retention upgrade.
