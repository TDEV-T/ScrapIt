---
tags: [scrapit, art, realism]
---
# Realism Art Direction

> Superseded on 2026-12-04 by [[Low Poly Art Direction]]: models are now low-poly flat-shaded. Lighting notes still apply.

Target: grounded, realistic junkyard. Fidelity tier 4 (PBR SurfaceAppearance) for hero props and arms, tier 3-4 MaterialVariants for the world. Details: [[Realistic Modeling]], [[Realistic Textures and PBR]], [[Realistic Lighting]].

## Rules
- **Value before color.** Junk reads through rust, dirt and edge wear, not saturation. Keep albedo saturation low; let lighting add mood.
- **No pure colors.** Albedo stays between sRGB ~30 and ~240. Real dirt is never black or white.
- **Scale is real.** 1 stud ≈ 0.28 m. Oil drum 0.88 m tall ≈ 3.1 studs; pallet 1.2 x 1.0 m ≈ 4.3 x 3.6 studs. Current `RustyBarrel` is 4.0 studs tall: slightly oversized, fine for readability, but keep consistent.
- **Wear tells a story.** Rust collects in seams and where water pools; paint chips on exposed edges; dirt gathers at the bottom.
- **Clusters, not rows.** Pile junk in groups of 3-5 with varied rotation and scale (Crack Oysters lesson).
- **Gameplay readability wins.** Punchable trash keeps a hover highlight; collectible scrap may carry a faint emissive rim so it stays visible in a busy scene.

## Asset list to upgrade
| Asset | Now | Target |
|---|---|---|
| CardboardBox | Part + Cardboard | Mesh with folded flaps, tape, water stain (SurfaceAppearance 512) |
| RustyBarrel | Part + CorrodedMetal | 55-gal drum mesh, ribs, dents, chipped paint over rust |
| ScrapHeap | Part | 2-3 mesh variants of mixed junk, shared trim sheet |
| TrashCube | Part + 3 detail parts | Baled-cube mesh with strapping, crushed-material normal map |
| Compactor | Studio parts | Hard-surface mesh, hazard stripes, oil leaks (decal) |
| Mech arms | Blender rig | PBR bake: painted steel + worn edges + grease |
