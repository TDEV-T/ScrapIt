---
name: blender-roblox
description: How to build Roblox game assets in Blender through the Blender MCP tools (mcp__Blender__*) - scene setup in studs, realistic PBR budgets, naming and pivots, textures, R15/R6 rigs and animations, FBX/glTF export settings that import at the right size, and bringing the result into Roblox Studio (3D Importer, MeshPart, SurfaceAppearance). Use whenever a model, prop, machine, trash item, building or animation for the game is made or edited in Blender.
---

# Blender for Roblox (via Blender MCP)

Cloned from Flip Pancakes to Get Rich and adapted for Scrap It (realistic look). Read `Knowledge/Realism Art Direction.md`,
`Knowledge/Realistic Modeling.md` and `Knowledge/Realistic Textures and PBR.md` first. Viewmodel arms: use `mech-arm-modeling`.
Settings below were checked against create.roblox.com docs (art/blender, accessories/creating-rigid/exporting,
characters/creating/blender-configurations) on 2026-10-11. When unsure, `http_get` those pages again.

## 1. Connect and look before changing

1. Blender must be running with the MCP add-on enabled. First call `mcp__Blender__get_objects_summary`
   (or `get_blendfile_summary_datablocks`) to see what is in the file. Never assume objects exist.
2. Use `execute_blender_code` (bpy) only when no other Blender tool does the job. Keep scripts short; print counts, not dumps.
3. Set the active object and selection explicitly before every operator (`bpy.ops` depends on mode + selection).
4. Do not delete or overwrite the user's objects without asking. Work on a copy or a new collection (`Roblox_Export`).
5. Check visually with `get_screenshot_of_window_as_image` or `render_viewport_to_path` after a change.

## 2. Scene setup (studs)

Roblox docs: set Blender units to match studs, so 1 Blender unit = 1 stud.

```python
import bpy
s = bpy.context.scene
s.unit_settings.system = 'NONE'          # Unit System: None  -> 1 BU = 1 stud
s.unit_settings.system_rotation = 'DEGREES'
```

- Up axis: Blender is Z-up, Studio is Y-up. The exporter converts (section 6). Model "front" facing -Y in Blender.
- A Roblox character is about 5 studs tall (R15 default ~5.2). Size props against that, e.g. a door 7 to 8 studs.
- Note: "1 metre = 3.57 studs" is Roblox's physics conversion (1 stud = 0.28 m). For modelling use 1 BU = 1 stud
  as the docs say; only convert if a model was built in metres.

## 3. Budgets and topology

Triangle budgets per asset: see `Knowledge/Realistic Modeling.md`. Hard limit 20,000 tris per MeshPart.

Check before export:

```python
import bpy
dg = bpy.context.evaluated_depsgraph_get()
for o in bpy.context.selected_objects:
    if o.type == 'MESH':
        m = o.evaluated_get(dg).to_mesh()
        m.calc_loop_triangles()
        print(o.name, len(m.loop_triangles))
        o.evaluated_get(dg).to_mesh_clear()
```

Rules: apply modifiers (Mirror, Bevel, Array) before export; no n-gons with holes; recalculate normals outward
(`bpy.ops.mesh.normals_make_consistent(inside=False)` in Edit mode); merge by distance; no loose verts;
bevel visible edges and use Weighted Normal for hard surfaces.

## 4. Objects, names, pivots

- One object per MeshPart. Name objects as they should appear in Studio (`Compactor_Plate`, `Barrel_Rusty`). No spaces/dots.
- Parts that animate separately (compactor plate, lids, wheels) are separate objects; rigid props are one object.
- Put the origin where Studio should pivot (barrel: base centre; door: hinge). Then apply transforms:
  `bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)` (rotation and scale = 0 / 1).
- Delete cameras, lights and helper objects from the export collection.
- Parts named in game code must keep their names (see the workspace contract in `Knowledge/Scrap It - Game Overview.md`).

## 5. Materials and textures

- Hero props use baked PBR maps; tiling surfaces use `MaterialVariant`.
- Texture: one atlas per model, power-of-two, 1024x1024 max (512 for small props). PBR maps go into a
  `SurfaceAppearance` in Studio (ColorMap, NormalMap, RoughnessMap, MetalnessMap).
- FBX export: Path Mode = Copy and enable Embed Textures (docs), or export textures separately and assign in Studio.
- UVs inside 0..1, no overlapping UVs if baking.

## 6. Export

FBX (Roblox docs settings):

```python
import bpy
bpy.ops.export_scene.fbx(
    filepath="/path/Asset.fbx",
    use_selection=True,
    apply_scale_options='FBX_SCALE_UNITS',   # Transform > Apply Scalings: FBX Unit Scale
    axis_forward='-Z', axis_up='Y',
    apply_unit_scale=True,
    object_types={'MESH', 'ARMATURE'},
    use_mesh_modifiers=True,
    mesh_smooth_type='FACE',
    add_leaf_bones=False,                    # no extra _end bones on rigs
    bake_anim=False,                         # True only for animation exports
    path_mode='COPY', embed_textures=True,
)
```

If the model imports too large, the docs list alternatives; glTF (`.gltf/.glb`) needs no scale adjustment:
`bpy.ops.export_scene.gltf(filepath="/path/Asset.glb", use_selection=True, export_yup=True)`.
Verify the axis options against the docs page if the import comes in rotated (Blender versions differ).

## 7. Into Studio

- Studio: File > Import 3D (the 3D Importer). This cannot be driven from the Blender MCP; the user imports the file,
  or upload it as an asset and insert it with `mcp__Roblox_Studio__insert_asset`.
- In Studio check: size in studs, pivot, `CollisionFidelity` (Box or Hull for props; never PreciseConvexDecomposition
  on many parts), `RenderFidelity` Automatic, `CanCollide`/`CanQuery`/`CanTouch` off for decoration, `Anchored` for static.
- Put game assets where the game expects them (e.g. `ReplicatedStorage.Assets.<Kind>`) with the same names.
- Look and lighting rules: `Knowledge/Realistic Lighting.md`.

## 8. Characters, rigs, animation

- Characters and animations follow R15 (or R6). Start from Roblox's Blender templates / the Roblox Blender plugin
  (docs: art/modeling/roblox-blender-plugin) instead of building bones by hand.
- R15 parts / joints use the standard names: HumanoidRootPart, LowerTorso, UpperTorso, Head, LeftUpperArm,
  LeftLowerArm, LeftHand, RightUpperArm, RightLowerArm, RightHand, LeftUpperLeg, LeftLowerLeg, LeftFoot,
  RightUpperLeg, RightLowerLeg, RightFoot; Motor6D joints: Root, Waist, Neck, LeftShoulder, LeftElbow, LeftWrist,
  RightShoulder, RightElbow, RightWrist, LeftHip, LeftKnee, LeftAnkle, RightHip, RightKnee, RightAnkle.
- Animate in Blender, export with `bake_anim=True` and the armature, then in Studio import into the Animation Editor
  on a rig with the same bone names, publish, and use the AnimationId. Keep frame rate 30 fps; set the action range.
- Simple loops for props/pets (bob, spin, crusher slam) are cheaper in Luau (TweenService / RenderStepped) than as animations.

## 9. Checklist before saying done

- Units None (studs), transforms applied, origin correct, normals outward, tris within budget.
- Exported with FBX Unit Scale (or glTF), imported at the right size and facing the right way.
- Names match what the game code looks up. Collision settings sensible. Screenshot from Studio checked.
- Say what was not checked (in-game lighting, mobile performance, animation on the real rig).

## 10. Z-fighting (flicker)

Two faces in the same plane, or nearly, flash as the camera moves. It is worse at distance.

- Never leave coplanar overlapping faces. Delete the hidden face, or offset the front one.
- Panels, plaques, stripes and text on a surface: stand at least 0.25 studs proud on large buildings and machines (learned in earlier games: 0.05-0.1 flickered). Small props can use less; verify in Studio.
- Details smaller than that offset belong in the texture or normal map, not in geometry.
- Big MeshParts with thin raised detail: `RenderFidelity = Precise`, because `Automatic` decimation flattens detail into the surface.
- Parts made in Luau (wraps, straps, stains): make the overlay's size differ from the base by at least 0.05 studs per axis it covers, never equal.
- Mirrored trims: check widths on both sides; a sign error collapses a piece to zero width.
- Check: Blender viewport overlay > Face Orientation and Merge by Distance for doubled faces; in Studio orbit the model near and far.

## 11. Shine: how each material should reflect

Shine comes from the Roughness and Metalness maps, not from a brighter ColorMap. Value table: `Knowledge/Realistic Textures and PBR.md`.

| Surface | Metalness | Roughness |
|---|---|---|
| Polished / freshly scraped steel | 1 | 0.15-0.3 |
| Bare worn steel | 1 | 0.35-0.5 |
| Galvanised / aluminium | 1 | 0.4-0.6 |
| Painted steel | 0 | 0.35-0.65 |
| Rust | 0 | 0.8-0.95 |
| Oil / grease film | 0 | 0.1-0.25 |

- A Blender asset needs all of ColorMap, NormalMap, RoughnessMap, MetalnessMap in `SurfaceAppearance`. ColorMap alone looks matte and flat.
- Bake roughness with Cycles bake type `ROUGHNESS`. For metalness, wire the metallic value into an Emission shader and bake `EMIT`. Set image colour space to Non-Color.
- Metal albedo stays mid to light grey (140-180). A dark metal albedo reads as black plastic.
- Bake the diffuse colour with Metallic set to 0 (metal bakes black), then restore it before baking metalness.
- Vary roughness: edges and scratches shinier, cavities and rust duller. A uniform value looks like plastic.
- Studio: `Lighting.EnvironmentSpecularScale = 1` and a Sky, or metal has nothing to reflect (`Knowledge/Realistic Lighting.md`).
- Part-built metal without maps: `Enum.Material.Metal` or `DiamondPlate`; keep `Reflectance` at 0-0.1, it is not PBR.

## 12. Low-poly workflow (current Scrap It style)

Art direction: `Knowledge/Low Poly Art Direction.md`. Builder: `assets/build_lowpoly.py`.

1. Build with few segments (cylinders 6-8 sides), no bevel modifier, flat shading (`use_smooth = False`).
2. Silhouette dents: move a few vertices a lot, not many vertices a little.
3. Palette UVs: one shared 64x64 `LowPoly_Palette.png`. For every face, set all its loop UVs to the centre of one swatch. Pick the swatch from the face's material plus a random shade (4 levels); some metal faces pick rust.
4. One material on every mesh, image texture only; no Roughness/Metalness/Normal maps.
5. Check tris against the budget table in the art-direction note; print them before export.
6. Export FBX as in section 6. In Studio every MeshPart shares one TextureID, so the whole set costs one small texture.

Sections 10 (z-fighting) still apply. Section 11 (PBR shine) applies only to assets that keep PBR maps.
