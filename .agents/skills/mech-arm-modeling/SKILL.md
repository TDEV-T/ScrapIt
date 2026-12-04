---
name: mech-arm-modeling
description: >-
  Workflow, rig hierarchy, wrist socket standards, and modular fist/arm modeling rules
  for the Scrap It! Blender viewmodel (`assets/MechArms_Modular.blend`) and Roblox Studio export.
  Use when creating, editing, rigging, animating, or swapping mechanical arms, gauntlets,
  and upgrade fist heads in Blender for Scrap It!.
---

# Scrap It! Modular Mech Arm Modeling & Rigging Guide

Use this skill whenever extending or swapping modular arms/fists in Blender for `Scrap It!`.

## Canonical Asset & Scene Layout

- **Source file**: `assets/MechArms_Modular.blend` (unit scale `1.0`, Blender `+Y` = forward, `+Z` = up, `30 fps`).
- **Armature**: `MechArms_Rig` (`35` bones, `show_in_front = True`).
- **Modular Collections**:
  - `ScrapIt_MechArms/Arm_Base_R`, `Arm_Base_L` -> `MechForearm_R`, `MechForearm_L`
  - `ScrapIt_MechArms/Hand_Mod_R`, `Hand_Mod_L` -> `MechHand_R`, `MechHand_L` (upgrade tier articulated mech hands, hidden when starter boxing gloves are active)
  - `ScrapIt_MechArms/Glove_Boxing_R`, `Glove_Boxing_L` -> `BoxingGlove_R`, `BoxingGlove_L` (starter red leather boxing gloves, weighted 100% to `Wrist_R` / `Wrist_L`)
  - `Preview_Studio` -> `FPS_PreviewCam`, `KeyLight`, `RimLight`, `FillLight`
- **Explicit Wrist Sockets**:
  - `WristSocket_R` and `WristSocket_L` (`Empty` `ARROWS` parented via `BONE` to `Forearm_R` / `Forearm_L` tail at `(±0.28, 0.0, 0.0)`).

## Coordinates & Joint Standards (Rest Pose)

1. **Shoulder/Arm Spacing**: `OFFSET_X = ±0.28` (`+0.28` Right, `-0.28` Left).
2. **Forearm Axis**:
   - Elbow joint center: `(±0.28, -0.335, 0.0)`
   - Wrist ball socket center: `(±0.28, 0.0, 0.0)`
   - Hydraulic piston along outer-top side (`x = ±0.28 ± 0.050`, `z = 0.042`).
3. **Bone Hierarchy (`MechArms_Rig`)**:
   - `Root` -> `Forearm_R` / `Forearm_L`
   - `Forearm_<side>` -> `Piston_<side>` (slides along `Y` up to `-0.045m` during punch impact)
   - `Forearm_<side>` -> `Wrist_<side>` (head `(±0.28, 0.0, 0.0)` -> tail `(±0.28, 0.135, 0.0)`)
   - `Wrist_<side>` -> finger chains:
     - `Thumb_1_<side>` -> `Thumb_2_<side>`
     - `Index_1_<side>` -> `Index_2_<side>` -> `Index_3_<side>`
     - `Middle_1_<side>` -> `Middle_2_<side>` -> `Middle_3_<side>`
     - `Ring_1_<side>` -> `Ring_2_<side>` -> `Ring_3_<side>`
     - `Pinky_1_<side>` -> `Pinky_2_<side>` -> `Pinky_3_<side>`

## Rules for Creating Swappable Fist / Upgrade Heads

When modeling a new Tier fist/claw/hammer attachment (`MechHand_<Tier>_R` / `_L`):

1. **Snap Origin to Wrist Socket**: Place the attachment's wrist connector center at `(±0.28, 0.0, 0.0)` facing `+Y` forward (`+Z` dorsal top).
2. **Rigid Hard-Surface Weighting (No Stretching)**:
   - Assign `1.0` weight per rigid mechanical chunk to its exact bone (`Wrist_<side>` for static/palm/hammer base, or `<Finger>_<Seg>_<side>` if articulated).
   - Verify `0` unweighted vertices via `get_scene_info` (`fields=["weights"]`).
3. **Separate Joint Geometry**: If fingers/claws animate, always add a spherical/cylindrical joint mesh at each bone head so rotation up to `-70 deg` never leaves hollow gaps.
4. **Clean Hard-Surface Normals & Poly Budget**:
   - Keep each arm (`Forearm + Hand`) under **~8,000–10,000 tris** for Roblox mobile performance.
   - Apply angle-based edge smoothing (`~36 deg`) so flat beveled armor plates do not show wavy shading.
5. **Mirror Safely**: Duplicate Right -> mirror vertices `X -> -X` -> `bmesh.ops.reverse_faces` so normals remain outward -> rename vertex groups `_R` to `_L`.

## Standard Materials & Actions

- **Materials**: `Mat_MechBlueArmor`, `Mat_MechCreamArmor`, `Mat_MechDarkSteel`, `Mat_MechChrome` (procedural edge wear + AO). Bake BaseColor/Roughness/Metallic maps before exporting to Roblox `SurfaceAppearance` if textured look is needed.
- **Saved Fake-User Actions (`30 fps`)**:
  - `FPS_Boxing_Idle` (frames `1–24`, loopable peek-a-boo boxing guard)
  - `FPS_Boxing_Jab_L` / `FPS_Boxing_Jab_R` (frames `1–12`: fast 1-2 snap jab with corkscrew twist & tight counter-guard)
  - `FPS_Boxing_JabJab_Combo` (frames `1–24`: chained Left-Right-Left jab combo)

## Roblox Export Checklist

1. Bake procedural shaders to an image texture (`EMIT` bake from `Base Color` to avoid Metallic blackening) and wire `MechArms_Albedo.png` into `Principled BSDF -> Base Color`.
2. Select `MechArms_Rig` + active `MechForearm_*` + target `MechHand_*`.
3. Export FBX (`Selected Objects`, `axis_forward='-Z'`, `axis_up='Y'`, `global_scale=1.0`, `Apply Scalings: FBX_SCALE_ALL`, `path_mode='COPY'`, `embed_textures=True`, disable `Add Leaf Bones` under Armature).
4. In Roblox Studio, preserve `WristSocket` `Attachment` at wrist base when assembling swappable `GloveModels` in `ReplicatedStorage`.
