---
tags: [scrapit, lessons]
sources: Crack Oysters to Get Rich/docs, KVP/Docs, red-button-game/Roblox-Obsidian-Vault
---
# Lessons from Past Games

What went wrong or worked in earlier projects, filtered for Scrap It.

## Crack Oysters to Get Rich
- **"Works but looks like a prototype."** First review: flat platforms, rows of identical props, hard noon light, no landmarks. Fix came from an art-direction doc written *before* polish (`docs/art-direction.md`): palette tokens, shape rules, lighting config in one `Config/Look.luau`. Do the same here: [[Realism Art Direction]].
- **Props must read at a glance.** The oyster was a pink blob nobody recognized. Test every trash type by silhouette from 20 studs.
- **Show the tool in hand.** Animations without a held tool looked fake. Scrap It already has viewmodel arms; every interaction needs an arm reaction.
- **New avatars use `AnimationConstraint`, not `Motor6D`.** `IsA("Motor6D")` returns false. Accept both and write `Transform` in `PreSimulation`.
- **Guides:** a flat Beam line did not read as direction. Use 3D arrow + ring + distance, plus an off-screen edge arrow.
- **Paid random items:** any Robux purchase with random outcome (including luck boosts) needs shown odds and `PolicyService:ArePaidRandomItemsRestricted` per player; default to restricted on failure.
- **Upload pipeline:** skip uploads whose hash is already in the asset registry.

## KVP
- **Blender to Roblox checklist** (`Guide_WeaponToCharacter.md`): convert curves/text to mesh, apply all transforms (non-uniform scale breaks animation), join parts that never move, parent moving parts instead, set origin at the grip, name `WPN_<Name>`, pack textures into the .blend.
- **Track assets in a CSV** (`model_checklist.csv`: Modeled, Textured, Rigged, Exported, In Roblox). Use the same for scrap props.

## red-button vault (research)
- Hard limit 20,000 tris per mesh; one material per mesh; OpenGL normals; metalness workflow.
- Texture density: 256 px per 5 studs, 512 per 10, 1024 per 20.
- Mobile budget: 300k-500k tris in view, 300-500 draw calls, transparency only 0 or 1.
- Reuse MeshId/TextureId so instances batch.
