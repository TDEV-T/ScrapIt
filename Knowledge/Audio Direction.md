---
tags: [scrapit, audio, soundscape]
source: src/ReplicatedStorage/Shared/SoundBank.luau, src/StarterPlayer/StarterPlayerScripts/Client/SfxPlayer.luau, src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau
---
# Audio Direction

Audio architecture for Scrap It, combining Studio-verified Creator Store IDs (`roblox-sfx`) with the layering & bus patterns from LihFolk Vault V2 (*Music and Adaptive Audio*, *Ambient Soundscapes - Layer Stacks, Overlapping Zones and Voice Pools*, *Sound Fundamentals*).

## Bus & Mixing Architecture (`SfxPlayer.luau`)
- **Single source of IDs**: Every asset ID, measured `Length`, `Volume`, pitch band, and `Category` lives in `src/ReplicatedStorage/Shared/SoundBank.luau`. No gameplay/UI/atmosphere module hardcodes `rbxassetid://`.
- **Three `SoundGroup` buses under `SoundService`**:
  1. `ScrapItSFXGroup` (`SimLimiter` Compressor `Threshold -6 / Ratio 2.0` + `WarmMixEQ` `High +1.5 / Mid +0.5 / Low +1.0`) scaled by `Master * SFX`.
  2. `ScrapItMusicGroup` (`WarmMusicEQ` `High -2.5 / Mid 0 / Low +1.5`) scaled by `Master * BGM` (with `[M]` instant pause/resume mute toggle).
  3. `ScrapItAmbienceGroup` (`DustyWindEQ` `High -3.0 / Mid +0.5 / Low +1.5`) scaled by `Master * Ambience`.
- **Live Audio Config**: Default category gains sit in `Config.AUDIO` (`src/ReplicatedStorage/Shared/Config.luau`) and can be adjusted live in-game via the Retro CRT `[O] VOL` (`AudioConfigModal`) panel in `HUDController.luau`.

## Dusty Wind BGM & Layered Soundscape
- **BGM (`SimBGM`)**: `rbxassetid://114905986210622` (*When the Dust Settles Underscore Ambient Only*, APMOfficial, `136.788 s`, `1.0x` pitch) — pure dusty ambient underscore (no distracting lead melody); starts at a random `TimePosition` and fades in over `2.0 s` on join so re-entries never hit the same seam. (Verified alternates: `116565742544806` *The Wind (Ambience Version)*, `1839957959` *Barren World*.)
- **Layered Ambience Beds (`AtmosphereController.luau`)**:
  - `AmbienceDesertWind` (`rbxassetid://9114057128`, `92.014 s`) — light whistley desert gusts modulated by `gust`.
  - `AmbienceWindHowl` (`rbxassetid://9113286969`, `37.020 s`) — blustery low wind howl swelling softly on stronger gusts.
  - `AmbienceRumble` (`rbxassetid://9118747853`, `40.139 s`) — subtle deep ground wind rumble.
- **Positional Dust-Gust One-Shot Pool**: 3 `Attachment` + `Sound` voices around `DustAnchor` cycling `DustGust1` (`9120697823`), `DustGust2` (`9120697982`), and `DustGust3` (`9120698415`) every `7–15 s` without repeating the same variant back-to-back, kept well under gameplay SFX.

## Gameplay SFX Balance
- **Punch vs Break vs Pickup**: Punch impacts (`HitCardboard`, `HitMetal`, `HitCube`, `HitPunchSub`) stay bright and crisp (`0.98–1.12x` pitch) at moderate volume (`Config.AUDIO.PunchHit = 0.80`) and duck on final break blows (`0.55x`) so `BreakCardboard` (`6586979979`), `BreakMetal` (`129111641485452`), and `PickupScrap` (`134602992766192`) remain unmasked.
- **Compactor Progress**: `CompactorFeed` shares `PickupScrap`'s crisp pop rising `1..10`; `CompactorProgressHum` (`1842359866`) scales pitch/volume smoothly while filling; `CompactorCrushLoop` (`75792460827319`) ramps during compacting until `CubeEject` (`18103166788`).
