---
tags: [scrapit, design, mutation, vfx]
sources: LihFolk Vault V2 (Particle Emitters In Depth, VFX Design Playbook, VFX Performance Budgets and Culling, Teardown - Fish It, Genre Playbook - Simulators)
---
# Mutation and VFX Direction

Design spec for **Scrap Mutations** (world trash -> dropped scrap -> Compactor mixing -> Mutated TrashCube) and client-budgeted aura VFX.

## Why Mutations Fit Scrap It
1. **Turns every pile into a visual hunt:** Mutated trash pieces in `TrashZone` glow/swirl with distinct aura VFX, giving players an instant reason to climb peaks and explore `CarGraveyard`, `Industrial`, and `MetalStrata`.
2. **Gives the Compactor "Alchemy / Recipe" depth:** Instead of feeding 10 identical scrap blindly, players can feed **10 of the same mutation** for a **Pure Mutated Cube**, or mix **2+ mutations** in one Compactor cycle to forge **Hybrid Cubes** (e.g., `Toxic + Volt = Plasma Cube`).
3. **Expands the Collection & Tower Trophy loop:** Delivered Mutated Cubes stack onto `CubeDeliveryStation` with their aura preserved, turning the shared cube tower into a visible trophy of rare mixes, and unlock entries in **Scrapdex**.

## Mutation Ladder (Server-Authoritative)
All rolls live in `ScrapLoopMath` / `TrashService` on the server (clients never roll mutations).

| Mutation | Spawn / Trigger | Cube Multiplier | VFX Silhouette |
|---|---|---|---|
| `Rusted` (Common) | Base yard / low-tier | `1.25x` | Rusty flake embers (`LightInfluence = 0`, warm orange-brown) |
| `Volt` (Uncommon) | `Industrial` / Overdrive / ShockKnuckle | `1.6x` | Snappy cyan electric arcs (`VelocityParallel` sparks + dark rim) |
| `Toxic` (Uncommon) | `CarGraveyard` / deep yard | `1.8x` | Rising acid green wisps + dark sludge contrast puff |
| `Molten` (Rare) | Heavy pieces / `PlasmaHammer` | `2.4x` | Rising magma embers + soft ember glow (`Shadows = false`) |
| `Void` / `Chromatic` (Mythic) | Shift #2+ / Low-Power Risk / GoldenRelic | `3.5x–5.0x` | Dark core ring + bright violet/gold orbiting stars |

### Compactor Mixing Rules
- Each scrap item carries `Mutation = "<Id>"` (default `"None"`).
- Inside `CompactorService`, `storedMutations: { [string]: number }` tracks the 10-scrap batch composition:
  - **Pure Cube (`>= 7/10` same mutation):** Outputs a **Pure Mutated Cube** (`<Mutation> Cube`) using that mutation's full multiplier.
  - **Hybrid Fusion (`2+` distinct mutations, `>= 3` each):** Matches a fusion table (e.g., `Volt + Toxic -> Bio-Plasma Cube 3.2x`, `Molten + Void -> Starforged Cube 5.5x`), rewarding deliberate sorting/feeding.
  - **Mixed Scraps:** Averages mutation multipliers cleanly so mixed feeds are never wasted.
- **No inventory bloat:** Player bag keeps a single `Scrap` count + a lightweight `MutationCounts` summary/attribute table (no 50-slot inventory micromanagement).

## VFX Architecture & Performance Rules (from LihFolk Vault V2)
1. **Server sets attributes only — Client renders VFX:** Server sets `Mutation` attribute on `PunchableTrash` / `ScrapChunk` / `TrashCube`. Clients spawn and pool the aura emitters locally (never clone `ParticleEmitter`s on the server).
2. **Distance-culled aura governor (Mobile-safe):**
   - Never attach live streaming emitters to all 300–1,000 yard pieces at once.
   - One shared client heartbeat/stepper (`MutationVfxController`) activates a **pool of at most 10–12 aura rigs** on the nearest mutated pieces within **65 studs**, and up to **6** on dropped mutated `ScrapItem`s / `TrashCube`s.
   - Farther mutated pieces (> 65 studs) use **cheap material/color tint** (no extra `Highlight` outline pass per piece, avoiding the `Highlights` draw-call trap).
3. **ParticleEmitter rules (`Particle Emitters In Depth` & `VFX Design Playbook`):**
   - Set `LightInfluence = 0` explicitly on all bright mutation emitters so they never turn grey in shadow.
   - Pair every bright additive layer with **one dark contrast layer** (dark rim/smoke puff) so Bloom does not turn mutated items into white blobs.
   - Put Sphere/Cylinder emission shapes on a **Part**, not an Attachment.
   - Keep mobile `Rate` low (`4–10/s` per emitter) and set `Shadows = false` on any `PointLight`.
4. **Preserve existing low-poly look:** Keep [[Low Poly Art Direction]] flat-shaded meshes intact; mutations read through aura VFX + subtle tint rather than bespoke high-poly textures.
