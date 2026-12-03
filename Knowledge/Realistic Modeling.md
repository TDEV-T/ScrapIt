---
tags: [scrapit, 3d, realism, blender]
---
# Realistic Modeling

How to build realistic hard-surface junk for Roblox. Pipeline skill: [[skills/roblox-3d-model/SKILL|roblox-3d-model]] (hard-surface route: `skills/roblox-3d-model/references/hard-surface-route.md`).

## High-to-low workflow
1. **Blockout** at real size (Blender units, 1 stud ≈ 0.28 m). Check silhouette from game camera distance.
2. **High poly**: bevels, dents, crumples. Use subdivision + support loops, or sculpt damage (Clay Strips, Crease, Inflate) on a dense copy. For crushed metal: Cloth sim or Simple Deform + Displace with a noise texture, then apply.
3. **Low poly**: retopo or Decimate to budget. Keep silhouette edges; flat faces can be very low. Weighted Normal modifier (keep sharp, face influence) gives clean shading on bevelled hard surfaces without a normal map.
4. **UV**: mark seams on hard edges, Smart UV Project as a start, pack with ~4-8 px margin at target res, consistent texel density across the set. One UV set, all in 0-1.
5. **Bake** high to low: normal (OpenGL), AO, curvature. Use a cage or extrusion ~0.01-0.03 m. Check for skewed waviness; add edge splits on UV seams of hard edges.
6. **Texture**: see [[Realistic Textures and PBR]].
7. **Export**: FBX, Apply Scalings = FBX Unit Scale, Forward Z, Up Y, no leaf bones. Origin at the logical base or grip (KVP checklist in [[Lessons from Past Games]]).

## Budgets for Scrap It
| Asset | Tris | Maps |
|---|---|---|
| Small scrap pickup | 150-600 | share one 512 atlas |
| Barrel / box / cube | 800-2,500 | 512 SurfaceAppearance |
| Scrap heap | 2,000-6,000 | 1024 trim sheet |
| Compactor / machines | 5,000-15,000 split into parts | 1024 |
| Viewmodel arms (always on screen) | 8,000-15,000 per arm | 1024 |

Hard cap 20,000 tris per MeshPart. Collision: Box for pickups and decor, Hull for barrels and cubes.

## Realism tricks that cost little
- **Bevel every edge** (even 1-2 mm). Perfect 90° edges are the biggest "fake" signal; they catch no light.
- **Floaters**: model bolts, rivets, vents as separate floating geo on the high poly; they bake into the normal map at no tri cost.
- **Variation from one mesh**: rotate, scale 0.9-1.1, and tint ColorMap via `SurfaceAppearance.Color`.
- **Damage pass**: dents and bends on the low poly, not only in the normal map; silhouette breakup sells realism.
- **Kitbash/trim sheet**: model the trim sheet once (rails, panels, bolts) and UV junk-heap pieces onto it.

## Free sources (check licence)
- Poly Haven: CC0 models, textures, HDRIs.
- ambientCG: CC0 PBR materials.
- Sketchfab: filter "Downloadable" + CC0 / CC-BY; credit CC-BY authors.
