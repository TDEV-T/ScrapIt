---
tags: [scrapit, art, stud, toybox]
supersedes: "[[Low Poly Art Direction]]"
sources: LihFolk Vault V2 (Environment Art Styles, Voxel Art - Studs Outlines and Style Kits, UI Style Directions, Case Study - Grow a Garden, Case Study - Pet Simulator 99)
---
# Toy-Box Stud Art Direction (B+ Hybrid)

Target direction for **Scrap It** (decided 2026-12-06): **B+ Hybrid — Studded Toy-Box interactables + Sunny WALL-E world identity**. Kids immediately read bright Toy-Box stud blocks, candy drops, and glowing mutated cube towers on mobile, while distant `Wasteland.HorizonMountains`, `Ruins`, and golden-sky daylight preserve Scrap It's WALL-E brand identity.

## Visual boundary (2-class rule from LihFolk Vault V2)
1. **Hub, Floor & Stations -> Toy-Box Stud Style:**
   - **Ground & Hub Pads (`Baseplate`, `YardDecor`, `PowerDock.Pad`, `CubeDeliveryStation.PlatformBase`)**: `Enum.Material.Plastic` + `Enum.SurfaceType.Studs`, warm sunny sand (`#EACA8E`), cream plazas, sunny gold & fresh mint station pads.
   - **Stations & Companion (`Compactor`, `CubeDeliveryStation`, `ScrapBot`)**: Repainted to Toy-Box Industrial (Sunny Gold, Tangerine, Fresh Mint, Deep Toy Navy `#28344A`, Bright Steel) with decorative studded `ToyBoxTrim` corner bricks (`CanCollide = false`, `CanQuery = false`).
2. **Trash Props, Drops & Cubes -> Original 3D Models + Vibrant Tints:**
   - **Trash Mountains (`TrashService.luau`)**: Retain the original modeled `LP_*` `MeshPart`s from `ServerStorage.Assets.LowPoly` (`LP_Car*`, `LP_Crate`, `LP_Drum*`, `LP_Container*`, `LP_SheetCrumpled`, `LP_ScrapCube*`) so silhouettes stay detailed; mutated pieces blend `0.38` toward their mutation hue (`Rusted`, `Volt`, `Toxic`, `Molten`, `Void`).
   - **Candy Scrap Drops (`ScrapService.luau`)**: Retain `ServerStorage.Assets.ScrapDrops` `MeshPart`s tinted brightly with `CANDY_SCRAP_PALETTE` (and mutation hues).
   - **TrashCubes (`CompactorService.luau`)**: Retain `ServerStorage.Assets.TrashCube` `MeshPart` tinted golden/mutated with glowing `Highlight` & aura VFX.
3. **Where Studs Stop (Vault Rule):**
   - `Neon` (PowerDock LED, HopperZone, eyes), screens (`StatusScreen`, `GridScreen`), and smooth metal (`Plate`, pistons, brackets) stay **smooth** so special materials pop against studded plastic.
4. **Background Horizon & Lighting -> Sunny WALL-E Identity:**
   - `Wasteland.HorizonMountains` & `Wasteland.Ruins` remain low-poly silhouettes in the distance.
   - `AtmosphereController.luau` syncs via `ReplicatedStorage` attribute `DayCycleStart` so every server starts at bright sunny daylight (`Config.START_CLOCK_TIME = 13.0`, `DAY_CYCLE_SECONDS = 360`) instead of random Unix-epoch dusk.

## UI Direction (`RetroTheme.luau`)
- Shifted from dark CRT `#100B05` to **Toy-Brick / Toy-Arcade** (`Bg` Toy Navy `#1C2640`, `Amber` Sunny Gold `#FFCE38`, `Bright` Cream `#FFF8E0`, `Dim` Sky-Steel `#628AC6`, `Cash` Mint `#7AF892`, `Alert` Coral `#FF5C52`).
- `StylePanel` uses `6 px` rounded toy corners, `3 px` borders, glossy top sheen (`AddScanlines`), corner stud rivets (`AddCornerTicks`), raised stud dots on header slabs (`AddHeaderSlab`), and panel opacity `<= 0.08` over bright scenes.
- `ControlsTerminal` (`> CMD // FIELD_OPS`) and Roblox `CoreGuiType.PlayerList` are removed/hidden on both desktop and mobile to keep the top corners uncluttered (`ShiftContractsPanel` sits cleanly at top-left `y = 66` on desktop).
- `HUDController.luau`, `PowerHud.luau`, and `ShiftHudController.luau` follow LihFolk Vault V2 (`Responsive UI for Phone Tablet Console and PC`, `Safe Areas and Insets`): dynamic `computeIsTouch()`, `GuiService:GetGuiInset()` safe topbar clearance, `>= 12 px` text, and `>= 48 px` touch targets. On mobile, `ClassSkillHudPill` is hidden and the right thumb cluster uses 1 dark holdable circular Attack button (`MobilePunchButton`, no accidental screen-tap punch in `GrabController.luau`) plus 2 circular buttons (`MobileSkillButton` + contextual `MobileActionButton`) around the native Jump button.
