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
   - Discrete segmented block meters (`[█████░░░░░]`, e.g., 15 blocks for `SCRAP`, 5 blocks for `COMPACTOR`) instead of smooth pills.
   - **Typography**: `Enum.Font.Arcade` for crisp 8-bit pixel English/numeric counters & terminal headers; `Enum.Font.Code` (`>= 15 px`) for monospace commands & Thai prompt strings so all characters render cleanly.
4. **Roblox safety & layout**:
   - `ScrapItHUD.DisplayOrder = 10`, `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`.
   - Keep top **64 px** clear on top-left so Roblox's topbar never overlaps the controls terminal.
   - Pop animations flash brightness/color or `UIScale` instead of mutating `TextSize` (prevents jitter/reflow).
   - Touch targets stay `>= 52` units (`168 x 56`).
