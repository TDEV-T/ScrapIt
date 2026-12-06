---
tags: [scrapit, ui, retro, crt, 8bit]
source: LihFolk UI Spec, ui-recipes, Cool Retro Term reference (2026-12-05)
---
# Retro CRT UI Direction

Visual direction for all screen HUD (`ScrapItHUD`) and in-world displays (`Compactor.StatusScreen`, `CubeDeliveryStation.GridScreen`, floating popups): **8-bit amber phosphor CRT terminal** modeled after classic Cool Retro Term monitors.

## Colour tokens (owned by `src/ReplicatedStorage/Shared/RetroTheme.luau`)
- **CRT Glass (`Bg`)**: `rgb(16, 11, 5)` (`#100B05`), `BackgroundTransparency = 0.14`
- **CRT Deep Bezel (`Bezel`)**: `rgb(28, 20, 11)` (`#1C140B`)
- **Recessed Track / Scanline Dark (`Track`)**: `rgb(36, 24, 10)` (`#24180A`)
- **Primary Amber Phosphor (`Amber`)**: `rgb(255, 174, 34)` (`#FFAE22`)
- **Bright Peak Phosphor (`Bright`)**: `rgb(255, 218, 106)` (`#FFDA6A`) — active segments, cursors, hitmarker, cash reward
- **Dim Phosphor (`Dim`)**: `rgb(168, 106, 22)` (`#A86A16`) — secondary borders, frame lines, unlit block slots
- **Header Slab Ink (`Ink`)**: `rgb(16, 11, 5)` — dark text inverted over solid `Amber` header bars
- **Alert / Bag Full (`Alert`)**: `rgb(255, 86, 48)` (`#FF5630`)
- **Credit Phosphor (`Cash`)**: `rgb(218, 245, 112)` (`#DAF570`)

## Construction rules (from LihFolk UI Spec & ui-recipes)
1. **Single theme module**: Never hardcode hex/RGB inside HUD components; read every token from `RetroTheme`.
2. **Sharp 8-bit corners**: Zero `UICorner` on panels, bars, buttons, crosshairs, or hitmarkers. Use `BorderSizePixel = 0` + uniform `2px` `UIStroke` (`Dim` or `Amber`) + `4px` pixel corner brackets.
3. **Cool Retro Term signatures**:
   - Inverted `Amber` header bars with dark `Ink` title text (e.g. `SYS // SCRAP_OPS`) and a blinking `█` terminal cursor (`2 Hz`).
   - Subtle horizontal CRT scanlines (`ClipsDescendants = true`) across panel backgrounds.
   - Bottom-Right horizontal `/ INVENTORY:` bar with a full-width edge-to-edge `Amber` header slab (`386 x 22 px`) + `[M] BGM:ON/OFF` toggle pill, 4 bordered slots holding `64x64` (`Enum.ResamplerMode.Pixelated`) 8-bit pixel sprites (`RetroTheme.Icons`: Scrap Gear, Cube Bale, Compactor Press, Cash Coin) + crisp `7 px` bordered slot meters (10-scrap Compactor quota), paired with a Bottom-Left `/ [U] UPGRADES:` dock card (full-width `204 x 22 px` header) and centered `UpgradeBayModal` (`U` / `PowerDock.LED` `[E]`) with pixel icons & soft UI feedback SFX (`UiOpen`, `UiClick`).
   - Discrete segmented level meters (`BuildSegmentedBar` with `SortOrder = LayoutOrder`, `Seg_01..Seg_NN`, `LayoutOrder = i`) so cells always fill strictly left-to-right without lexical sorting bugs.
   - **Typography**: `Enum.Font.Arcade` for crisp 8-bit pixel English/numeric counters & terminal headers; `Enum.Font.Code` (`>= 15 px`) for monospace commands & Thai prompt strings so all characters render cleanly.
4. **CRT Glitch & Input Ergonomics**:
   - **Glitch-In (`RetroTheme.PlayGlitchIn`)**: horizontal sync X-jitter (`±11 px` settling to `0`) + 2 scan-tear bright bars + stroke/opacity flicker over `~0.17 s` when booting HUD, opening/collapsing `ControlsTerminal`, spawning `TerminalToast`, or switching `TargetPrompt` targets (`PlayGlitchPulse` on cash updates).
   - **Near-Death / Low-Power CRT Screen Glitch (`LowPowerGlitchController.luau`, `LowPowerGlitchMath.luau`, `Config.LOW_POWER_GLITCH`)**: when battery (`Power / MaxPower` while not charging) or `Humanoid.Health` drops to `<= 30%`, `LowPowerGlitchGui` (`DisplayOrder = 4`, below `PowerHud` and `ScrapItHUD`) renders a calm, non-intrusive edge perimeter vignette (`C.Alert` gradient strips + 8-bit corner brackets), subtle camera-scoped `LowPowerGlitchCC` desaturation (max `-0.14`, leaving `PostApocCC` in `Lighting` untouched), and brief `~0.11 s` horizontal scan-tear bursts strictly in the outer top/bottom bands spaced `0.85–2.1 s` apart (never flashing full-screen or covering the center crosshair, and suppressing scan-tear jitter when `ReducedMotionEnabled` is true). Stepping onto `PowerDock` (`PowerCharging = true`) or dying resets it smoothly.
   - **FPS Mouse & Tooltip Control**: Keep `LockFirstPerson` mouse lock during combat (`LMB` punches cleanly), toggle `ControlsTerminal` (`> CMD // FIELD_OPS` <-> `> [H] CMD`) anytime via **`H`** without unlocking mouse, OR press **`LeftAlt`/`RightAlt`** to enable `CursorUnlockModal` (`Modal = true`), freeing the cursor to click `[X]` directly while suppressing combat clicks (`CursorFree`).
5. **Roblox safety & layout**:
   - `ScrapItHUD.DisplayOrder = 10`, `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`.
   - Keep top **64 px** clear on top-left so Roblox's topbar never overlaps the controls terminal.
   - Pop animations flash brightness/color or `UIScale` instead of mutating `TextSize` (prevents jitter/reflow).
   - Touch targets stay `>= 52` units (`168 x 56`).
