---
tags: [scrapit, overview]
source: src/ (read 2026-12-03)
---
# Scrap It - Game Overview

First-person junkyard game. The player punches trash, collects scrap, feeds a compactor, and stacks the cubes it makes on a delivery grid for cash.

## Core loop
1. **Punch trash** (`PunchController` client raycast, `TrashService` validates). Trash types live in `TrashTypes.luau`: CardboardBox (2 HP), RustyBarrel (2 HP), ScrapHeap (3 HP). Each drops 1 scrap.
2. **Pick up scrap** by looking at it (`GrabController`, magnet pickup). Cap: `MAX_SCRAP = 15`. Scrap despawns after 120 s.
3. **Throw scrap** into the compactor hopper (auto-aim within 26 studs). Capacity 5 scrap per cube.
4. **Compactor** (`CompactorService`) slams for 2.2 s and ejects a `TrashCube` (tag).
5. **Carry cubes** (max 6) to `CubeDeliveryStation`, place on a 4x4 grid that stacks layer by layer. Reward 25 per cube.

## Code map
| File | Role |
|---|---|
| `src/ReplicatedStorage/Shared/Config.luau` | Every tunable |
| `src/ReplicatedStorage/Shared/Remotes.luau` | RemoteEvents, created by server |
| `src/ReplicatedStorage/Shared/TrashTypes.luau` | Trash definitions (color, size, Material) |
| `src/ServerScriptService/Server/TrashService.luau` | Spawns trash in `TrashSpawns`, validates punches |
| `src/ServerScriptService/Server/ScrapService.luau` | Scrap drops, pickup/throw validation |
| `src/ServerScriptService/Server/CompactorService.luau` | Compactor state machine, cube spawn, grid |
| `src/StarterPlayer/StarterPlayerScripts/Client/FirstPersonView.luau` | Viewmodel mech arms, finger bones, punch profile, shake |
| `.../Client/GrabController.luau` | Look-to-interact, hover highlight |
| `.../Client/HUDController.luau` | HUD |

## Workspace contract (built in Studio, not in Rojo)
`TrashZone`, `TrashSpawns`, `ScrapDrops`, `Compactor` (`HopperZone`, crusher, eject point), `CubeDeliveryStation` (`PlatformBase`, `GridScreen`). Rename one and the service silently does nothing.

## Current look
Everything is Parts + built-in `Enum.Material` (Cardboard, CorrodedMetal, Fabric, Slate) with color tints and decal-like stain parts. No SurfaceAppearance, MaterialVariant or Lighting setup in code. Arms come from `assets/MechArms_Modular.blend` ([[skills/roblox-3d-model/SKILL|roblox-3d-model]], `mech-arm-modeling` skill).

## Known gaps
- Server keeps cash on attributes only; no DataStore seen.
- Cube grid is one shared station; no per-player plot.
- See [[Realism Art Direction]] for the visual upgrade plan.
