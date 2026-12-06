---
tags: [scrapit, art, lowpoly]
supersedes: "[[Realism Art Direction]]"
---
# Low Poly Art Direction

> Evolved on 2026-12-06 into [[Toy-Box Stud Art Direction]] (B+ Hybrid): interactable trash cores, crates, containers, candy drops, `TrashCube`s, and hub pads now use vibrant Toy-Box Studs (`Plastic` + `SurfaceType.Studs`), while distant `Wasteland.HorizonMountains`, `Ruins`, and hero props (`LP_Car*`, `LP_Drum*`, `LP_TV`, `LP_Gear*`) retain these low-poly silhouettes.

Previous target for Scrap It (decided 2026-12-04): **low-poly, flat-shaded models in a realistic hazy wasteland**. Mood comes from lighting, dust and scale; models stay simple and cheap. Builder: `assets/build_lowpoly.py`. Skill: [[skills/blender-roblox/SKILL|blender-roblox]] section 12.

## Rules
- **Flat shading, hard facets.** No smooth shading, no bevel modifiers, no normal maps. Shape reads through silhouette and facet light.
- **One palette texture for everything.** `LowPoly_Palette.png` (64x64). Every face's UVs collapse onto one swatch. All meshes share one TextureID, so Roblox loads one tiny image.
- **Colour variation per face, not per pixel.** Each face picks one of 4 shades of its material, ~20% of metal faces pick a rust swatch. This replaces rust masks, grime and wear maps.
- **Low segment counts.** Cylinders 6-8 sides (12 for hero round shapes), spheres 8x5, no subdivision unless it adds silhouette.
- **Dents in the silhouette, not in maps.** Displace a few vertices strongly instead of many weakly.
- **Palette.** Muted rust, oxide, dusty paint; no pure colours. Values live in `PALETTE` in the builder.

## Budgets
| Asset | Tris |
|---|---|
| Scatter prop | 20-300 |
| TrashCube / bale | 100-400 |
| PowerDock | 600-1,500 |
| Junk heap | 1,500-4,000 |
| Wall cluster | 3,000-7,000 |
| Crane / tower landmark | 500-1,500 |

## Scene
- Haze and lighting carry the realism: [[Realistic Lighting]] still applies.
- Landmarks from the reference: tower cranes on the horizon, a steel watchtower near the clearing, ruined blocks in the haze.
