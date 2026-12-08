---
tags: [scrapit, ui, vide, luau, architecture, traps]
source: Scrap It Vide 0.4.1 migration (2026-12-08)
---
# Vide UI Architecture

Guidelines, module layout, and verified runtime traps for all client UI in Scrap It using **Vide (`centau/vide@0.4.1`)**. Pair with [[Knowledge/Retro CRT UI Direction|Retro CRT UI Direction]] and [[Knowledge/Toy-Box Stud Art Direction|Toy-Box Stud Art Direction]] for visual tokens and sharp 90° CRT styling.

## Module Layout

### Ingame (`src/`)
- `src/ReplicatedStorage/Shared/VideTheme.luau`: Declarative Vide wrappers around `RetroTheme` tokens (`Colors`, `Fonts`, `Icons`, `PlayGlitchIn`, `PlayGlitchPulse`), hooks (`useAttribute`, `useViewport`), and UI primitives (`BorderStroke`, `TextOutline`, `StrokeSafePad`, `PixelIcon`, `TerminalPanel`, `TerminalButton`, `StrokeSafeGrid`, `SegmentedBar`, `HollowPurpleEmblem`).
- `src/StarterPlayer/StarterPlayerScripts/Client/HUDController.luau`: Thin coordinator (~790 lines) owning shared top-level `source` state (`shopOpen`, `audioOpen`, `summaryOpen`, `cursorFree`, `compactorStored`, `gridPlaced`, `toastSignal`, `nowSec`, `targetPrompt`, `mobileAction`), `UserInputService` shortcuts (`U`, `O`, `M`, `Escape`, `Shift`), `Network.*` listeners, spatial compactor audio/steam VFX, `RunService.RenderStepped` look-context loop, and `Vide.mount` onto `PlayerGui`.
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/`:
  - `CombatHud.luau`: `MatchTerminal`, `InventoryContainer` (`224x68` compact top-right / `386x106` desktop), Desktop-only `UpgradeDockButton` & `ClassSkillHudPill`, `Crosshair`, `HitMarker`, `TargetPrompt`, `TerminalToast`, Mobile Thumb Cluster (`MobilePunchButton`, `MobileSkillButton` with Gojo `HollowPurpleEmblem` & circular `UIGradient` `SkillCdVeil`, `MobileActionButton`), plus `UpgradePcSurface` mounted into `workspace.UpgradeComputer.UC_ScreenPlate`.
  - `UpgradeBayModal.luau`: `704x396` 6-tab terminal (`PLAYER`, `CRUSHER`, `BOTS`, `FISTS`, `SCRAPDEX`, `PASSES`), positioned safely below `TopSafeY()`, with `EquippedClassSkillCard` in `PLAYER`, centered `ViewportFrame` skin previews in `FISTS`, and `PassCard` 2x2 grid in `PASSES`.
  - `AudioModal.luau`: `AudioConfigModal` (`444x382`) with 8 interactive slider rows synced with `SfxPlayer`.
  - `SummaryModal.luau`: `MatchSummaryCard` (`560x420`) with reward pills and `vide.indexes` leaderboard + headshots + return countdown.
- `src/StarterPlayer/StarterPlayerScripts/Client/PowerHud.luau`: Standalone `PowerHud` `ScreenGui` stacked cleanly under `InventoryContainer` on mobile/compact screens.
- `src/StarterPlayer/StarterPlayerScripts/Client/ShiftHudController.luau`: Shift Contracts HUD pill/modal (`J`) + `ContractBoardSurface` mounted onto `workspace.ContractBoard.CB_BoardScreen`.

### Lobby (`lobby_src/`)
- `lobby_src/ReplicatedStorage/Shared/LobbyVideTheme.luau`: Lobby Vide primitives wrapping `ToyTheme`.
- `lobby_src/StarterPlayer/StarterPlayerScripts/Client/FistArmoryController.luau`: Reactive Vide `FistArmoryModal` (`760x540`) with centered `GetBoundingBox()` 3D `ViewportFrame` spin, world `SpinShowcase` rotation, Skins Gacha & Locker, 2x2 Gamepasses, and 3-column Next-Shift Supplies.
- `lobby_src/StarterPlayer/StarterPlayerScripts/Client/LobbyHudController.client.luau`: Mounts unified `LobbyHUD` (`PlayCard`, `StatsCard`, `SideMenuDock`, `ToastBanner`, `ClassGachaModal`, `FistArmoryModal`, `PodControlPanel`) plus Lo-Fi BGM and `ClientReady`.

## Vide 0.4.1 Traps & Rules (Verified in Studio PlaySolo)

1. **`derive()` and `cleanup()` MUST run inside `Vide.mount()` / `Vide.root()`**:
   - **Trap**: Calling `Vide.derive(...)`, `VideTheme.useViewport()`, or `VideTheme.useAttribute(...)` inside `Init()` before `Vide.mount()` throws:
     `cannot use derive() outside a stable or reactive scope`.
   - **Fix**: Initialize `useViewport()`, `useAttribute()`, `derive()`, and `effect()` inside `Vide.mount(function() ... end, playerGui)`. If an outer coordinator needs `vpState`, declare `local vpState: VideTheme.ViewportState` outside and assign `vpState = VideTheme.useViewport()` inside `Vide.mount(...)`. Outside `mount`, compute booleans via plain helper functions (`local function anyModalOpen() return shopOpen() or audioOpen() end`) instead of `derive()`.

2. **Never pass `nil` to `Vide.cleanup(...)`**:
   - **Trap**: Helper subscription APIs that return `nil` (for example `SfxPlayer.OnAudioConfigChanged(...)`) cause:
     `vide.cleanup: attempt to index nil with 'destroy'`.
   - **Fix**: Guard fire-and-forget callbacks with a `mounted` boolean flipped inside `cleanup(function() mounted = false end)`. (Note: ByteNet packet `.listen(...)` *does* return a disconnect function and is safe to call on cleanup.)

3. **`PixelIcon` `Size` type normalization**:
   - **Trap**: Passing a pixel integer (`Size = 20`) to a helper expecting `UDim2` throws `Unable to assign property Size. UDim2 expected, got number` when Vide applies properties.
   - **Fix**: Both `VideTheme.PixelIcon` and `LobbyVideTheme.PixelIcon` normalize `number`, `UDim2`, and `() -> (number | UDim2)` into `Prop<UDim2>`.

4. **Do not let `PlayGlitchIn` overwrite reactive corner HUD `Position`**:
   - **Trap**: Calling `PlayGlitchIn(panel, panelPos(), ...)` at `t = 0` captures `TopSafeY()`/`HudScale()` before `GuiService:GetGuiInset()` finishes settling, then overwrites `panel.Position` after `task.wait`, causing `PowerTerminal` to overlap `InventoryContainer` by ~13px.
   - **Fix**:
     - `VideTheme.useViewport()` and `LobbyVideTheme.useViewport()` subscribe to `GuiService:GetPropertyChangedSignal("TopbarInset")` (plus a `0.25s` delayed `syncAll()`).
     - Anchor corner HUD stacks cleanly (`PowerHud` mobile offset uses `vp.TopSafeY() + 68 * vp.HudScale() + 8`) and animate mount with `PlayGlitchPulse` (stroke/opacity only) instead of mutating `Position`.

5. **Instance Streaming wait before `Vide.mount` on 3D `SurfaceGui`s**:
   - Always poll briefly (`for _ = 1, 40 do ... task.wait(0.25) end`) for parts like `UC_ScreenPlate` / `CB_BoardScreen` and their `ProximityPrompt`s before mounting `UpgradePcSurface` or `ContractBoardSurface`.

6. **Argon & Wally Tooling**:
   - After `wally install`, touch `argon.project.json` (port `4759`) and `lobby.project.json` (port `4760`) so Argon reloads `Packages/`.
   - Always build/check with `argon build argon.project.json` and `argon build lobby.project.json` (not `rojo build`), plus `lune` `luau.compile` across changed `.luau` files, and run `python tools/sync_vault.py` after adding or removing files in `src/` or `Knowledge/`.

## Related
- [[Knowledge/Retro CRT UI Direction|Retro CRT UI Direction]]
- [[Knowledge/Toy-Box Stud Art Direction|Toy-Box Stud Art Direction]]
- [[Knowledge/Lessons from Past Games|Lessons from Past Games]]
