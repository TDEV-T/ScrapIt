---
tags: [scrapit, textures, pbr, realism]
---
# Realistic Textures and PBR

Roblox PBR = metalness workflow. Skills: [[skills/roblox-texture-gen/SKILL|roblox-texture-gen]] (quick AI skins), [[skills/roblox-3d-model/SKILL|roblox-3d-model]] (bake).

## Which Roblox tool
| Need | Use |
|---|---|
| Ground, walls, big tiling surfaces | `MaterialVariant` in MaterialService (Color/Normal/Roughness/Metalness, `StudsPerTile`) applied by `BasePart.MaterialVariant` or override a base material |
| Unique mesh (barrel, compactor, arms) | `SurfaceAppearance` on the MeshPart |
| Extra rust/oil stains on parts | `Decal` with alpha, or a second overlay mesh with `AlphaMode = Overlay` |
| Many props, cheap | Built-in `Enum.Material` + tint (what the game does now) |

## PBR value ranges (physically plausible)
| Material | Albedo (sRGB) | Metalness | Roughness |
|---|---|---|---|
| Bare steel | 140-180 grey | 1 | 0.3-0.5 |
| Rust | 80-130, orange-brown | 0 | 0.75-0.95 |
| Painted metal | paint color | 0 | 0.4-0.7 |
| Chipped edge (bare metal) | 150-180 | 1 | 0.3 |
| Cardboard | 140-170 tan | 0 | 0.85-0.95 |
| Wet cardboard | ~20% darker | 0 | 0.5-0.7 |
| Rubber / tyre | 30-50 | 0 | 0.8-0.95 |
| Concrete | 110-160 | 0 | 0.85-0.95 |
| Oil / grease | 20-40 | 0 | 0.1-0.3 |

Metalness is 0 or 1 except at transitions. Rust is **not** metal (metalness 0).

## Layering a realistic junk material
1. Base material (painted steel).
2. Edge wear: curvature map mask → bare metal (metal 1, low roughness).
3. Rust: AO + cavity + noise mask → rust (metal 0, high roughness), heavier at bottom and seams.
4. Dirt/grime: gradient from bottom + AO, darken albedo, raise roughness.
5. Streaks: vertical noise from bolts and edges (rain runoff).
6. Roughness variation: never a flat value; break it with grunge.

Tools: Substance Painter smart masks, or free: Blender shader nodes (Pointiness/AO/Noise) baked to images, ArmorPaint, Material Maker.

## Roblox specifics
- Normal maps OpenGL (+Y up). Flat = 127,127,255.
- Map size: 256 px / 5 studs, 512 / 10, 1024 / 20. Roughness, metalness, emissive are 8-bit greyscale.
- Roughness can look shinier in Roblox than in Blender: add ~+0.1.
- Reuse one ColorMap with `SurfaceAppearance.Color` tints for variants (free).
- Wait for "Successfully uploaded compressed SurfaceAppearance" before judging.
- Needs `Lighting.Technology = Future` or `ShadowMap` for specular to read; see [[Realistic Lighting]].
