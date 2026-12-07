"""Build 7 sculpted hard-surface Fist Skins in assets/MechArms_Modular.blend,
bake 1024x1024 AO/emissive Albedo textures, export Roblox-ready FBX files
to assets/export/MechArms_<SkinId>.fbx, and render a verification contact sheet.

Run with:
    blender -b assets/MechArms_Modular.blend --python tools/build_fist_skins.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EXPORT_DIR = os.path.join(REPO_ROOT, "assets", "export")
PREVIEW_OUT = os.path.join(EXPORT_DIR, "fist_skins_sheet.png")
os.makedirs(EXPORT_DIR, exist_ok=True)

WRIST_X = 0.28
SKIN_IDS = [
    "ScrapIron",
    "HazardBumper",
    "VoltDriver",
    "ToxicCrusher",
    "MoltenForge",
    "VoidSingularity",
    "GoldenRelic",
]


def get_or_create_collection(name: str, parent=None):
    col = bpy.data.collections.get(name)
    if not col:
        col = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(col)
    return col


def make_ao_material(name: str, base_rgb, metallic=0.35, roughness=0.4, emit_strength=0.0):
    mat = bpy.data.materials.get(name)
    if mat:
        bpy.data.materials.remove(mat)
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Emission Strength"].default_value = emit_strength
    bsdf.inputs["Emission Color"].default_value = (*base_rgb, 1.0)

    if emit_strength > 0.0:
        bsdf.inputs["Base Color"].default_value = (*base_rgb, 1.0)
        emit_node = nt.nodes.new("ShaderNodeEmission")
        emit_node.inputs["Color"].default_value = (*base_rgb, 1.0)
        emit_node.inputs["Strength"].default_value = 1.0
        emit_node.name = "BakeColorNode"
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    else:
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 8
        ao.inputs["Distance"].default_value = 0.06
        ao.inputs["Color"].default_value = (*base_rgb, 1.0)

        dark_col = (base_rgb[0] * 0.42, base_rgb[1] * 0.42, base_rgb[2] * 0.42, 1.0)
        mix_ao = nt.nodes.new("ShaderNodeMix")
        mix_ao.data_type = "RGBA"
        mix_ao.inputs["A"].default_value = dark_col
        mix_ao.inputs["B"].default_value = (*base_rgb, 1.0)
        nt.links.new(ao.outputs["AO"], mix_ao.inputs["Factor"])

        # Subtle procedural edge highlight from Geometry.Pointiness
        geom = nt.nodes.new("ShaderNodeNewGeometry")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.52
        ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
        ramp.color_ramp.elements[1].position = 0.64
        ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
        nt.links.new(geom.outputs["Pointiness"], ramp.inputs["Fac"])

        hi_col = (
            min(1.0, base_rgb[0] * 1.25 + 0.08),
            min(1.0, base_rgb[1] * 1.25 + 0.08),
            min(1.0, base_rgb[2] * 1.25 + 0.08),
            1.0,
        )
        mix_edge = nt.nodes.new("ShaderNodeMix")
        mix_edge.data_type = "RGBA"
        mix_edge.inputs["B"].default_value = hi_col
        nt.links.new(ramp.outputs["Color"], mix_edge.inputs["Factor"])
        nt.links.new(mix_ao.outputs["Result"], mix_edge.inputs["A"])
        nt.links.new(mix_edge.outputs["Result"], bsdf.inputs["Base Color"])

        emit_node = nt.nodes.new("ShaderNodeEmission")
        emit_node.name = "BakeColorNode"
        emit_node.inputs["Strength"].default_value = 1.0
        nt.links.new(mix_edge.outputs["Result"], emit_node.inputs["Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    return mat


def add_box(bm, center, size, rot_deg=(0, 0, 0), bevel=0.0, bevel_segs=2, mat_idx=0):
    rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    scale = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    xf = Matrix.Translation(Vector(center)) @ rot @ scale
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=xf)
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = True
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel,
            offset_type="OFFSET",
            segments=bevel_segs,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )


def add_cyl(bm, center, radius, depth, segs=12, rot_deg=(0, 0, 0), bevel=0.0, mat_idx=0):
    rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    xf = Matrix.Translation(Vector(center)) @ rot
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=radius,
        radius2=radius,
        depth=depth,
        matrix=xf,
    )
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = True
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel,
            segments=1,
            affect="EDGES",
            clamp_overlap=True,
        )


def add_sphere(bm, center, radius, segs=14, rings=10, mat_idx=0, scale=(1, 1, 1)):
    xf = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    res = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius, matrix=xf)
    for v in res["verts"]:
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = True


def build_skin_bmesh(skin_id: str):
    bm = bmesh.new()
    cx = WRIST_X
    mats = []

    if skin_id == "ScrapIron":
        mats = [
            make_ao_material("Mat_ScrapSteel", (0.48, 0.53, 0.60), metallic=0.65, roughness=0.38),
            make_ao_material("Mat_ScrapDark", (0.18, 0.21, 0.25), metallic=0.7, roughness=0.45),
            make_ao_material("Mat_ScrapBrass", (0.84, 0.62, 0.20), metallic=0.8, roughness=0.3),
        ]
        add_cyl(bm, (cx, 0.025, 0.0), 0.056, 0.055, segs=10, rot_deg=(90, 0, 0), bevel=0.004, mat_idx=1)
        add_box(bm, (cx, 0.115, 0.0), (0.125, 0.13, 0.095), bevel=0.012, mat_idx=0)
        add_box(bm, (cx, 0.12, 0.048), (0.105, 0.095, 0.024), bevel=0.006, mat_idx=1)
        add_box(bm, (cx, 0.195, -0.005), (0.142, 0.062, 0.092), rot_deg=(-8, 0, 0), bevel=0.012, mat_idx=1)
        for ix in (-1.5, -0.5, 0.5, 1.5):
            add_cyl(bm, (cx + ix * 0.031, 0.228, -0.002), 0.012, 0.024, segs=6, rot_deg=(90, 0, 0), bevel=0.002, mat_idx=2)
        add_box(bm, (cx - 0.068, 0.095, -0.012), (0.045, 0.095, 0.058), rot_deg=(8, -10, -8), bevel=0.009, mat_idx=1)

    elif skin_id == "HazardBumper":
        mats = [
            make_ao_material("Mat_HazardYellow", (0.98, 0.72, 0.10), metallic=0.2, roughness=0.35),
            make_ao_material("Mat_HazardSlate", (0.12, 0.14, 0.17), metallic=0.5, roughness=0.45),
            make_ao_material("Mat_HazardChrome", (0.76, 0.80, 0.86), metallic=0.9, roughness=0.22),
            make_ao_material("Mat_HazardGlow", (1.0, 0.82, 0.16), metallic=0.0, roughness=0.2, emit_strength=1.8),
        ]
        add_box(bm, (cx, 0.022, 0.0), (0.115, 0.052, 0.092), bevel=0.008, mat_idx=1)
        add_box(bm, (cx, 0.112, 0.0), (0.132, 0.125, 0.096), bevel=0.012, mat_idx=0)
        add_box(bm, (cx, 0.196, -0.004), (0.152, 0.068, 0.102), bevel=0.010, mat_idx=1)
        for sx in (-0.042, 0.042):
            add_box(bm, (cx + sx, 0.20, -0.004), (0.032, 0.072, 0.106), bevel=0.004, mat_idx=3)
            add_cyl(bm, (cx + sx, 0.10, 0.056), 0.014, 0.115, segs=10, rot_deg=(90, 0, 0), mat_idx=2)
        add_box(bm, (cx - 0.070, 0.095, -0.01), (0.048, 0.09, 0.056), rot_deg=(8, -10, -8), bevel=0.008, mat_idx=0)

    elif skin_id == "VoltDriver":
        mats = [
            make_ao_material("Mat_VoltNavy", (0.12, 0.20, 0.36), metallic=0.55, roughness=0.32),
            make_ao_material("Mat_VoltCopper", (0.88, 0.46, 0.18), metallic=0.85, roughness=0.28),
            make_ao_material("Mat_VoltCyan", (0.18, 0.90, 1.0), metallic=0.0, roughness=0.15, emit_strength=2.2),
        ]
        add_cyl(bm, (cx, 0.024, 0.0), 0.054, 0.052, segs=12, rot_deg=(90, 0, 0), bevel=0.004, mat_idx=0)
        add_cyl(bm, (cx, 0.058, 0.0), 0.062, 0.024, segs=12, rot_deg=(90, 0, 0), bevel=0.003, mat_idx=1)
        add_box(bm, (cx, 0.125, 0.0), (0.122, 0.12, 0.092), bevel=0.012, mat_idx=0)
        add_box(bm, (cx, 0.205, -0.004), (0.144, 0.046, 0.078), bevel=0.010, mat_idx=2)
        for sx in (-0.036, 0.036):
            add_cyl(bm, (cx + sx, 0.115, 0.056), 0.014, 0.095, segs=10, rot_deg=(90, 0, 0), mat_idx=2)
            add_cyl(bm, (cx + sx, 0.088, 0.056), 0.018, 0.016, segs=10, rot_deg=(90, 0, 0), mat_idx=1)
            add_cyl(bm, (cx + sx, 0.138, 0.056), 0.018, 0.016, segs=10, rot_deg=(90, 0, 0), mat_idx=1)
        add_box(bm, (cx - 0.066, 0.098, -0.012), (0.044, 0.092, 0.054), rot_deg=(8, -10, -8), bevel=0.009, mat_idx=0)

    elif skin_id == "ToxicCrusher":
        mats = [
            make_ao_material("Mat_ToxicOlive", (0.15, 0.25, 0.17), metallic=0.4, roughness=0.4),
            make_ao_material("Mat_ToxicBlack", (0.09, 0.10, 0.11), metallic=0.6, roughness=0.42),
            make_ao_material("Mat_ToxicLime", (0.42, 1.0, 0.28), metallic=0.0, roughness=0.18, emit_strength=2.2),
        ]
        add_cyl(bm, (cx, 0.024, 0.0), 0.058, 0.054, segs=10, rot_deg=(90, 0, 0), bevel=0.004, mat_idx=1)
        add_box(bm, (cx, 0.12, 0.0), (0.132, 0.128, 0.098), bevel=0.014, mat_idx=0)
        for sx in (-0.036, 0.036):
            add_cyl(bm, (cx + sx, 0.115, 0.056), 0.016, 0.092, segs=10, rot_deg=(90, 0, 0), mat_idx=2)
        add_box(bm, (cx, 0.198, -0.004), (0.148, 0.054, 0.092), bevel=0.009, mat_idx=1)
        for ix in (-1, 0, 1):
            add_box(bm, (cx + ix * 0.044, 0.232, -0.004), (0.024, 0.036, 0.034), bevel=0.004, mat_idx=2)
        add_box(bm, (cx - 0.070, 0.095, -0.01), (0.048, 0.092, 0.058), rot_deg=(8, -10, -8), bevel=0.009, mat_idx=0)

    elif skin_id == "MoltenForge":
        mats = [
            make_ao_material("Mat_ForgeIron", (0.14, 0.10, 0.10), metallic=0.75, roughness=0.38),
            make_ao_material("Mat_ForgeLava", (1.0, 0.28, 0.05), metallic=0.0, roughness=0.2, emit_strength=2.6),
            make_ao_material("Mat_ForgeGold", (1.0, 0.72, 0.14), metallic=0.1, roughness=0.25, emit_strength=1.8),
        ]
        add_cyl(bm, (cx, 0.022, 0.0), 0.058, 0.052, segs=10, rot_deg=(90, 0, 0), bevel=0.004, mat_idx=0)
        add_box(bm, (cx, 0.118, 0.0), (0.136, 0.122, 0.098), bevel=0.012, mat_idx=0)
        add_box(bm, (cx, 0.122, 0.004), (0.146, 0.056, 0.108), bevel=0.008, mat_idx=1)
        add_box(bm, (cx, 0.198, -0.004), (0.154, 0.058, 0.102), bevel=0.011, mat_idx=0)
        add_box(bm, (cx, 0.226, -0.004), (0.142, 0.026, 0.088), bevel=0.005, mat_idx=2)
        for sx in (-0.048, 0.048):
            add_cyl(bm, (cx + sx, 0.06, 0.065), 0.016, 0.075, segs=8, rot_deg=(-25, 0, 0), bevel=0.003, mat_idx=0)
            add_cyl(bm, (cx + sx, 0.056, 0.096), 0.011, 0.014, segs=8, rot_deg=(-25, 0, 0), mat_idx=1)
        add_box(bm, (cx - 0.074, 0.095, -0.01), (0.050, 0.094, 0.060), rot_deg=(8, -10, -8), bevel=0.010, mat_idx=0)

    elif skin_id == "VoidSingularity":
        mats = [
            make_ao_material("Mat_VoidObsidian", (0.11, 0.08, 0.20), metallic=0.65, roughness=0.25),
            make_ao_material("Mat_VoidPurple", (0.78, 0.28, 1.0), metallic=0.0, roughness=0.15, emit_strength=2.5),
            make_ao_material("Mat_VoidCyan", (0.28, 0.90, 1.0), metallic=0.0, roughness=0.15, emit_strength=2.6),
        ]
        add_cyl(bm, (cx, 0.025, 0.0), 0.064, 0.024, segs=16, rot_deg=(78, 0, 12), bevel=0.004, mat_idx=1)
        add_box(bm, (cx, 0.095, 0.0), (0.115, 0.105, 0.088), bevel=0.014, mat_idx=0)
        add_sphere(bm, (cx, 0.184, 0.0), 0.050, segs=14, rings=10, mat_idx=1)
        add_sphere(bm, (cx, 0.184, 0.0), 0.032, segs=12, rings=8, mat_idx=2)
        add_box(bm, (cx - 0.068, 0.168, 0.0), (0.026, 0.118, 0.040), rot_deg=(0, 0, -16), bevel=0.006, mat_idx=0)
        add_box(bm, (cx + 0.068, 0.168, 0.0), (0.026, 0.118, 0.040), rot_deg=(0, 0, 16), bevel=0.006, mat_idx=0)
        add_box(bm, (cx, 0.156, 0.058), (0.038, 0.095, 0.024), rot_deg=(-18, 0, 0), bevel=0.006, mat_idx=0)
        add_box(bm, (cx - 0.066, 0.092, -0.012), (0.042, 0.088, 0.050), rot_deg=(8, -10, -8), bevel=0.009, mat_idx=0)

    elif skin_id == "GoldenRelic":
        mats = [
            make_ao_material("Mat_RelicGold", (1.0, 0.80, 0.18), metallic=0.88, roughness=0.22),
            make_ao_material("Mat_RelicRich", (0.85, 0.58, 0.08), metallic=0.90, roughness=0.25),
            make_ao_material("Mat_RelicMarble", (0.94, 0.92, 0.88), metallic=0.05, roughness=0.28),
            make_ao_material("Mat_RelicGem", (0.28, 0.94, 1.0), metallic=0.0, roughness=0.1, emit_strength=2.2),
        ]
        add_cyl(bm, (cx, 0.024, 0.0), 0.056, 0.052, segs=12, rot_deg=(90, 0, 0), bevel=0.004, mat_idx=2)
        add_box(bm, (cx, 0.12, 0.0), (0.130, 0.126, 0.096), bevel=0.014, mat_idx=0)
        add_box(bm, (cx, 0.118, 0.048), (0.052, 0.052, 0.022), rot_deg=(0, 45, 0), bevel=0.004, mat_idx=3)
        add_box(bm, (cx, 0.198, -0.004), (0.146, 0.058, 0.094), bevel=0.011, mat_idx=1)
        for ix in (-1.5, -0.5, 0.5, 1.5):
            add_box(bm, (cx + ix * 0.032, 0.228, -0.003), (0.020, 0.022, 0.026), bevel=0.003, mat_idx=3)
        add_box(bm, (cx - 0.070, 0.095, -0.01), (0.048, 0.092, 0.056), rot_deg=(8, -10, -8), bevel=0.009, mat_idx=0)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, mats


def create_rigged_pair(skin_id: str, rig, col_r, col_l):
    bm_r, mats = build_skin_bmesh(skin_id)

    mesh_r = bpy.data.meshes.new(f"Skin_{skin_id}_R_Mesh")
    bm_r.to_mesh(mesh_r)
    for m in mats:
        mesh_r.materials.append(m)

    obj_r = bpy.data.objects.new(f"Skin_{skin_id}_R", mesh_r)
    col_r.objects.link(obj_r)
    obj_r.parent = rig
    vg_r = obj_r.vertex_groups.new(name="Wrist_R")
    vg_r.add(list(range(len(mesh_r.vertices))), 1.0, "REPLACE")
    mod_r = obj_r.modifiers.new(name="Armature", type="ARMATURE")
    mod_r.object = rig
    bm_r.free()

    # Smooth & UV unwrap obj_r FIRST, then mirror mesh_r (including its clean UVMap!) for obj_l
    for o in list(bpy.context.selected_objects):
        o.select_set(False)
    obj_r.select_set(True)
    bpy.context.view_layer.objects.active = obj_r
    bpy.ops.object.shade_auto_smooth(angle=math.radians(36))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.025)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj_r.select_set(False)

    mesh_l = mesh_r.copy()
    mesh_l.name = f"Skin_{skin_id}_L_Mesh"
    bm_l = bmesh.new()
    bm_l.from_mesh(mesh_l)
    for v in bm_l.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm_l, faces=bm_l.faces)
    bmesh.ops.recalc_face_normals(bm_l, faces=bm_l.faces)
    bm_l.to_mesh(mesh_l)
    bm_l.free()

    obj_l = bpy.data.objects.new(f"Skin_{skin_id}_L", mesh_l)
    col_l.objects.link(obj_l)
    obj_l.parent = rig
    obj_l.vertex_groups.clear()
    vg_l = obj_l.vertex_groups.new(name="Wrist_L")
    vg_l.add(list(range(len(mesh_l.vertices))), 1.0, "REPLACE")
    mod_l = obj_l.modifiers.new(name="Armature", type="ARMATURE")
    mod_l.object = rig

    obj_l.select_set(True)
    bpy.context.view_layer.objects.active = obj_l
    bpy.ops.object.shade_auto_smooth(angle=math.radians(36))
    obj_l.select_set(False)

    return obj_r, obj_l, mats


def bake_skin_albedo(skin_id: str, obj_r, obj_l, mats):
    img_path = os.path.join(EXPORT_DIR, f"Skin_{skin_id}_Albedo.png")
    img = bpy.data.images.new(f"Skin_{skin_id}_Albedo", width=1024, height=1024)
    img.filepath_raw = img_path
    img.file_format = "PNG"

    # Switch temporarily to Cycles CPU for EMIT bake
    scene = bpy.context.scene
    prev_engine = scene.render.engine
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16

    tex_nodes = []
    for m in mats:
        nt = m.node_tree
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        bake_color = nt.nodes.get("BakeColorNode")
        if bake_color:
            nt.links.new(bake_color.outputs["Emission"], out.inputs["Surface"])
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.select = True
        nt.nodes.active = tex
        tex_nodes.append((m, tex))

    # Bake ONLY obj_r (obj_l shares the identical mirrored UVMap!)
    for o in list(bpy.context.selected_objects):
        o.select_set(False)
    obj_l.hide_render = True
    obj_r.select_set(True)
    bpy.context.view_layer.objects.active = obj_r
    bpy.ops.object.bake(type="EMIT", margin=8)
    obj_l.hide_render = False
    img.save()

    # Replace material slots with ONE single clean baked Albedo material so Roblox imports 1 MeshPart per hand!
    baked_mat = bpy.data.materials.new(name=f"Mat_Skin_{skin_id}_Baked")
    baked_mat.use_nodes = True
    nt = baked_mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.35
    bsdf.inputs["Metallic"].default_value = 0.3

    for obj in (obj_r, obj_l):
        obj.data.materials.clear()
        obj.data.materials.append(baked_mat)
        for p in obj.data.polygons:
            p.material_index = 0

    scene.render.engine = prev_engine
    return img_path


def main():
    rig = bpy.data.objects.get("MechArms_Rig")
    if not rig:
        raise RuntimeError("MechArms_Rig not found in MechArms_Modular.blend")

    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.objects.active = rig

    forearm_l = bpy.data.objects.get("MechForearm_L")
    forearm_r = bpy.data.objects.get("MechForearm_R")
    for name in ("BoxingGlove_L", "BoxingGlove_R", "MechHand_L", "MechHand_R"):
        o = bpy.data.objects.get(name)
        if o:
            o.hide_set(True)
            o.hide_render = True

    root_col = bpy.data.collections.get("ScrapIt_MechArms") or bpy.context.scene.collection
    skins_col = get_or_create_collection("Skin_Attachments", root_col)

    # Clean old generated skins if re-running
    for obj in list(bpy.data.objects):
        if obj.name.startswith("Skin_"):
            bpy.data.objects.remove(obj, do_unlink=True)

    # Set idle pose for preview renders
    idle_act = bpy.data.actions.get("FPS_Boxing_Idle")
    if idle_act and rig.animation_data:
        rig.animation_data.action = idle_act
        bpy.context.scene.frame_set(1)

    built_pairs = []
    for sid in SKIN_IDS:
        col_r = get_or_create_collection(f"Skin_{sid}_R", skins_col)
        col_l = get_or_create_collection(f"Skin_{sid}_L", skins_col)
        obj_r, obj_l, mats = create_rigged_pair(sid, rig, col_r, col_l)
        bake_skin_albedo(sid, obj_r, obj_l, mats)

        # Export FBX in REST pose (so Roblox 3D Importer matches BoxingAnimData RestCF!)
        rig.data.pose_position = "REST"
        bpy.context.view_layer.update()
        for o in list(bpy.context.selected_objects):
            o.select_set(False)
        for o in (rig, forearm_l, forearm_r, obj_l, obj_r):
            if o:
                o.hide_set(False)
                o.hide_render = False
                o.select_set(True)
        bpy.context.view_layer.objects.active = rig

        fbx_path = os.path.join(EXPORT_DIR, f"MechArms_{sid}.fbx")
        bpy.ops.export_scene.fbx(
            filepath=fbx_path,
            use_selection=True,
            axis_forward="-Z",
            axis_up="Y",
            global_scale=1.0,
            apply_scale_options="FBX_SCALE_ALL",
            path_mode="COPY",
            embed_textures=True,
            add_leaf_bones=False,
            bake_anim=False,
        )
        print(f"EXPORTED: {fbx_path} (tris R={sum(max(0, len(p.vertices)-2) for p in obj_r.data.polygons)})")

        # Render FPS preview shot in POSE (FPS_Boxing_Idle)
        rig.data.pose_position = "POSE"
        bpy.context.view_layer.update()
        scene = bpy.context.scene
        scene.camera = bpy.data.objects.get("FPS_PreviewCam")
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.resolution_x = 640
        scene.render.resolution_y = 360
        scene.render.filepath = os.path.join(EXPORT_DIR, f"_preview_{sid}.png")
        bpy.ops.render.render(write_still=True)

        # Hide after export so only one skin shows at a time
        obj_r.hide_set(True)
        obj_r.hide_render = True
        obj_l.hide_set(True)
        obj_l.hide_render = True
        built_pairs.append(sid)

    # Restore BoxingGloves visibility before saving .blend
    for name in ("BoxingGlove_L", "BoxingGlove_R"):
        o = bpy.data.objects.get(name)
        if o:
            o.hide_set(False)
            o.hide_render = False

    bpy.ops.wm.save_mainfile()
    print("DONE:", built_pairs)


if __name__ == "__main__":
    main()
