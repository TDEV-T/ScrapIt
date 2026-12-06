---
tags: [scrapit, lighting, realism]
---
# Realistic Lighting

PBR materials look flat without matching lighting. Put all values in one config module (Crack Oysters used `Config/Look.luau`), not scattered in Studio.

## Baseline (Sunny WALL-E Golden-Sky Day -> Peach Sunset -> Cobalt Twilight, no rain)
Implemented dynamically in `src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau` using synced server time (`Config.DAY_CYCLE_SECONDS = 240`, `START_CLOCK_TIME = 14.0`). Bright blue-to-honey sunny daylight keeps `WallECubeTowers` skyscrapers, candy scrap, and `HubPlazaFloor` vivid and kid-friendly, while night renders as crisp cobalt twilight instead of murky darkness:

| Setting | Sunny Day (`12:00`) | Sunset (`17:30`) | Cobalt Twilight (`0:00`) |
|---|---|---|---|
| `Brightness` | `2.65` | `2.30` | `1.55` |
| `ExposureCompensation` | `0.12` | `0.15` | `0.14` |
| `Ambient` / `OutdoorAmbient` | `(132,122,108)` / `(184,176,158)` | `(134,118,98)` / `(186,166,142)` | `(98,106,138)` / `(146,158,196)` |
| `Atmosphere` `Density` / `Offset` / `Haze` | `0.24` / `0.34` / `1.8` | `0.27` / `0.30` / `2.05` | `0.20` / `0.35` / `1.65` |
| `Atmosphere` `Color` / `Decay` | `(245,222,168)` / `(140,184,224)` | `(250,198,134)` / `(172,146,186)` | `(134,158,206)` / `(88,102,148)` |
| `PostApocCC` (`Brightness`/`Contrast`/`Sat`) | `+0.04` / `+0.05` / `+0.10` | `+0.04` / `+0.06` / `+0.08` | `+0.03` / `+0.05` / `+0.04` |
| `Bloom` (`Intensity`/`Threshold`) | `0.34` / `1.65` | `0.34` / `1.65` | `0.34` / `1.65` |
| `SunRays.Intensity` | `0.07` | `0.07` | `0.07` |
| `Clouds` (`Cover` / `Density`) | `0.42` / `0.46` | `0.46` / `0.48` | `0.42` / `0.44` |

- **Dust & Ambience**: Warm golden-ochre dust puffs (`DustAnchor`) plus gentle low-volume breeze (`0.05–0.11`) so `SimBGM` & pop SFX stay cozy (rain disabled).
- **Hero Worklights**: Warm amber `PointLight`s on `Compactor`, `CubeDeliveryStation`, and `PowerDock.LED` scale smoothly up from dusk into night without heavy per-light shadow casting.

## Notes
- Realism comes from contrast between shadow and light, not saturation.
- Put `PointLight`/`SpotLight` with `Shadows = true` only on hero lights (compactor lamp); each shadowed light costs.
- **Horizon Silhouette & Offset (from LihFolk Vault — `Atmosphere Sky Clouds and Post-Processing`)**: Keep `Atmosphere.Offset` around `0.30–0.35` paired with `Density` `0.20–0.27` so `Wasteland.HorizonMountains` silhouette cleanly against the sky without skybox ghosting, and raise `Haze` (`1.65–2.05`) so `Color`/`Glare` blend far rings naturally.
- **Invisible Boundary (`Kill Planes, Map Boundaries and Out-of-Bounds Recovery`)**: Keep `Boundary` walls `Transparency = 1`, `CanQuery = false`, `CastShadow = false` so invisible barriers never block combat or camera raycasts while surrounding trash mountains provide the diegetic edge.
- Test on a low-end phone: Future lighting falls back, so the scene must still read under Voxel/ShadowMap.
