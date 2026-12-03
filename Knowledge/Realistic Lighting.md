---
tags: [scrapit, lighting, realism]
---
# Realistic Lighting

PBR materials look flat without matching lighting. Put all values in one config module (Crack Oysters used `Config/Look.luau`), not scattered in Studio.

## Baseline (overcast junkyard, late afternoon)
| Setting | Value |
|---|---|
| `Lighting.Technology` | `Future` (PC/console), auto-downgrades on low devices |
| `Brightness` | 2-3 |
| `EnvironmentDiffuseScale` / `EnvironmentSpecularScale` | 1 / 1 (key for PBR reflections) |
| `Ambient` / `OutdoorAmbient` | dark, ~(40,40,45) / (110,110,115) |
| `ClockTime` | 16.5-17.5 (long shadows) |
| `ShadowSoftness` | 0.2-0.4 |
| `Atmosphere` | Density 0.3-0.4, Haze 1-2, Glare 0-0.3, warm-grey Color |
| `ColorCorrection` | Saturation -0.1 to -0.2, Contrast +0.05 to +0.1, slight warm Tint |
| `Bloom` | Intensity 0.3-0.5, Threshold 1.5-2 (only hot spots) |
| `SunRays` | Intensity 0.05 |
| `Sky` | Overcast skybox matching the HDRI mood |

## Notes
- Realism comes from contrast between shadow and light, not saturation.
- Put `PointLight`/`SpotLight` with `Shadows = true` only on hero lights (compactor lamp); each shadowed light costs.
- Test on a low-end phone: Future lighting falls back, so the scene must still read under Voxel/ShadowMap.
