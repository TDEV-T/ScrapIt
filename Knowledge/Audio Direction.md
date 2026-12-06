---
tags: [scrapit, audio, soundscape]
source: src/ReplicatedStorage/Shared/SoundBank.luau, src/StarterPlayer/StarterPlayerScripts/Client/SfxPlayer.luau, src/StarterPlayer/StarterPlayerScripts/Client/AtmosphereController.luau
---
# Audio Direction

Audio architecture for Scrap It, combining Studio-verified Creator Store IDs (`roblox-sfx`) with the layering & bus patterns from LihFolk Vault V2 (*Music and Adaptive Audio*, *Ambient Soundscapes - Layer Stacks, Overlapping Zones and Voice Pools*, *Sound Fundamentals*).

## Bus & Mixing Architecture (`SfxPlayer.luau`)
- **Single source of IDs**: Every asset ID, measured `Length`, `Volume`, pitch band, and `Category` lives in `src/ReplicatedStorage/Shared/SoundBank.luau`. No gameplay/UI/atmosphere module hardcodes `rbxassetid://`.
- **Three `SoundGroup` buses under `SoundService` (Lo-Fi Warm Mix)**:
  1. `ScrapItSFXGroup` (`SimLimiter` Compressor `Threshold -6 / Ratio 2.0` + `WarmMixEQ` `High -4.5 / Mid +1.2 / Low +2.2` + `LofiRoom` Reverb `WetLevel -22 / Decay 0.42s`) scaled by `Master * SFX`.
  2. `ScrapItMusicGroup` (`WarmMusicEQ` `High -8.0 / Mid +1.5 / Low +2.8` + `LofiTapeWow` Chorus `Depth 0.09 / Mix 0.14 / Rate 0.35`) scaled by `Master * BGM` (with `[M]` instant pause/resume mute toggle).
  3. `ScrapItAmbienceGroup` (`DustyWindEQ` `High -6.0 / Mid 0 / Low +2.0`) scaled by `Master * Ambience`.
- **Live Audio Config**: Default category gains sit in `Config.AUDIO` (`src/ReplicatedStorage/Shared/Config.luau`) and can be adjusted live in-game via the `[O] VOL` (`AudioConfigModal`) panel in `HUDController.luau`.

## Dusty Lo-Fi BGM & Layered Wind Soundscape
- **BGM (`SimBGM`)**: `rbxassetid://126807821538768` (*Dusty Vinyl Lofi*, Studio-verified `120.064 s`, `0.98x` tape pitch, Volume `0.14`) — warm dusty vinyl lo-fi beat paired with the wind/dust beds; starts at a random `TimePosition` and fades in over `2.0 s` on join so re-entries never hit the same seam. (Verified alternates: `102648459914879` *dusty chill lofi mix*, `9046865270` *Glowing Light (Bed Version)*.)
- **Layered Ambience Beds (`AtmosphereController.luau`)**:
  - `AmbienceDesertWind` (`rbxassetid://9114057128`, `92.014 s`) — light whistley desert gusts modulated by `gust`.
  - `AmbienceWindHowl` (`rbxassetid://9113286969`, `37.020 s`) — blustery low wind howl swelling softly on stronger gusts.
  - `AmbienceRumble` (`rbxassetid://9118747853`, `40.139 s`) — subtle deep ground wind rumble.
- **Positional Dust-Gust One-Shot Pool**: 3 `Attachment` + `Sound` voices around `DustAnchor` cycling `DustGust1` (`9120697823`), `DustGust2` (`9120697982`), and `DustGust3` (`9120698415`) every `7–15 s` without repeating the same variant back-to-back, kept well under gameplay SFX.

## Gameplay SFX Balance
- **Punch vs Break vs Pickup**: Punch impacts (`HitCardboard`, `HitMetal`, `HitCube`, `HitPunchSub`) stay bright and crisp (`0.98–1.12x` pitch) at moderate volume (`Config.AUDIO.PunchHit = 0.80`) and duck on final break blows (`0.55x`) so `BreakCardboard` (`6586979979`), `BreakMetal` (`129111641485452`), and `PickupScrap` (`134602992766192`) remain unmasked.
- **Compactor Progress**: `CompactorFeed` shares `PickupScrap`'s crisp pop rising `1..10`; `CompactorProgressHum` (`1842359866`) scales pitch/volume smoothly while filling; `CompactorCrushLoop` (`75792460827319`) ramps during compacting until `CubeEject` (`18103166788`).
