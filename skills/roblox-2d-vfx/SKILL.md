---
name: pixel-vfx-roblox-pipeline
description: End-to-end pipeline for creating crisp 2D Pixel Art sprite sheets (VFX and characters), configuring Roblox Flipbook layouts, and rendering pixel-perfect animations in Roblox Studio using ImageLabel (ResampleMode.Pixelated) or ParticleEmitter. Use when generating 2D pixel assets, sprite sheet grids (2x2, 4x4, 8x8), or building 2D combat/VFX animations in Roblox.
---

# 2D Pixel Art & VFX Pipeline for Roblox

This skill standardizes the workflow for generating pixel-art sprite sheets (both VFX and 2D characters) and rendering them cleanly in Roblox Studio without bilinear blurring, frame skipping, or mobile lag.

## 1. Sprite Sheet & Grid Specifications (Lock Before Generation)
- **Supported Grid Layouts:** Strictly use `2x2` (4 frames), `4x4` (16 frames), or `8x8` (64 frames). Do not use unsupported layouts like `3x3` or `5x5`.
- **Target Canvas Resolutions:**
  - `4x4` grid: `512x512` total (`128x128` per frame) or `256x256` total (`64x64` per frame).
  - `8x8` grid: `1024x1024` total (`128x128` per frame) or `512x512` total (`64x64` per frame).
  - Never exceed `1024x1024` to prevent automatic Roblox texture downscaling.
- **No Empty Cells Rule:** Every cell in the grid must be populated. If an animation has fewer frames than the grid capacity (e.g., 8 frames in a `4x4` grid), duplicate/loop frames or hold the final frame until all slots are filled.
- **Scaling & Transparency:** Always export `.png` with a 100% transparent alpha channel and scale using **Nearest-Neighbor** only.
- **Character-Specific Rules:**
  - Split sheets by state (`Idle`, `Run`, `Attack`, `Skill`, `Hurt`).
  - Lock a consistent ground pivot/anchor point across all frames so characters do not jitter vertically or horizontally.
  - Maintain uniform pixel density, outline thickness, and color palette across all units and enemies.

## 2. Procedural Generation & Metadata Output
When generating assets via scripts (e.g., Python/Pillow or HTML Canvas):
1. Render pixel art at native low resolution (`64x64` or `128x128`) before upscaling via Nearest-Neighbor into the target grid.
2. Output a companion metadata config (JSON or Luau table) containing:
   - Asset name and grid layout (`2x2`, `4x4`, or `8x8`)
   - Total active frames and recommended FPS
   - Impact/hit frame index (for syncing damage numbers and hitboxes)
   - Loop mode (`Loop` vs `OneShot`)

## 3. Roblox Studio Rendering Rules
Choose the renderer based on where the visual lives:

### A. 2D UI (`ScreenGui`) or World-Space `BillboardGui` / `SurfaceGui` (Recommended for Crisp Pixel Art)
- Use an `ImageLabel` and explicitly set:
  ```lua
  imageLabel.ResampleMode = Enum.ResamplerMode.Pixelated
  ```
- Set `ImageRectSize` to a single frame's dimensions (e.g., `Vector2.new(128, 128)`).
- Drive `ImageRectOffset` via `RunService.RenderStepped` or `Heartbeat` using delta time (`dt`) multiplied by the game's speed multiplier (e.g., `1x` or `2x`).

### B. 3D World Ambient Effects (Sparks, Smoke, Debris)
- Use `ParticleEmitter` attached to an `Attachment` or `BasePart`.
- Set `FlipbookLayout` to match the sheet (`Grid2x2`, `Grid4x4`, or `Grid8x8`).
- Set `FlipbookMode` to `OneShot` for burst skills or `Loop` for continuous auras.
- Note: `ParticleEmitter` does not support `ResampleMode.Pixelated`; reserve it for secondary particles and use `BillboardGui` + `ImageLabel` (`Pixelated`) for primary crisp pixel skills and characters.

## 4. Combat Sync & Performance Checklist
- **Hit Sync:** Trigger damage calculations, floating damage/heal numbers, and screen shake on the exact impact frame defined in the sprite metadata.
- **Speed Multiplier (`2x` / `AUTO`):** Ensure animation frame timers, cooldowns, and tween durations all scale from a shared `GameSpeed` state.
- **Pooling & Mobile Safety:** Reuse `ImageLabel` instances via object pooling instead of rapidly instantiating/destroying UI elements during heavy wave combat. Verify readability and touch targets on mobile viewports.