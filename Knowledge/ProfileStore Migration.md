# ProfileStore migration

Lobby and In-game share `ScrapIt_PlayerProfiles_v2`, keyed by `Player_<UserId>`. The first session copies `ScrapIt_PlayerData_v1` into the profile while it holds the session lock. If the legacy read fails, the session closes and the player can retry. The legacy store remains available as the pre-cutover snapshot.

Lobby updates its class and Lobby Scrap fields. In-game updates its progression fields. Both places use the same session implementation and retain fields outside the current place's changes. The source Place keeps the session until the player leaves. The destination waits for ProfileStore to acquire it.

## Release

Close both Places to players for the cutover, publish both code versions, and shut down every running server that still uses v1. Confirm the Lobby teleport target belongs to the same experience and runs the new In-game build before reopening. This prevents an old server from writing v1 after a profile has already imported it. Verify a migrated account in both Places and check the teleport handoff in a released test experience before opening to players.

Studio uses the in-memory ProfileStore mock. Test live DataStore and TeleportService behavior in a released test experience. After real players progress on v2, preserve or migrate their v2 progress before rolling back. The original v1 snapshot only contains progress through cutover.
