import math
import os

import bpy
from mathutils import Vector


PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODEL_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "generated")
BLEND_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "source")


def reset_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (
        bpy.data.meshes,
        bpy.data.curves,
        bpy.data.materials,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(datablocks):
            if block.users == 0:
                datablocks.remove(block)


def material(name, color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1.0)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if emission is not None:
        emission_input = shader.inputs.get("Emission Color") or shader.inputs.get("Emission")
        strength_input = shader.inputs.get("Emission Strength")
        if emission_input is not None:
            emission_input.default_value = (*emission, 1.0)
        if strength_input is not None:
            strength_input.default_value = emission_strength
    return result


def apply_material(obj, value):
    obj.data.materials.append(value)


def apply_transform(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)


def add_bevel(obj, width, segments=2):
    if width <= 0:
        return
    modifier = obj.modifiers.new("Soft toy edges", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.select_set(False)


def add_box(name, location, dimensions, mat, bevel_width=0.0):
    bpy.ops.mesh.primitive_cube_add(location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    apply_transform(obj)
    add_bevel(obj, bevel_width)
    apply_material(obj, mat)
    return obj


def add_cylinder(
    name,
    location,
    radius,
    depth,
    mat,
    vertices=16,
    rotation=(0.0, 0.0, 0.0),
    bevel_width=0.0,
    radius_top=None,
):
    if radius_top is None:
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=vertices,
            radius=radius,
            depth=depth,
            location=location,
            rotation=rotation,
        )
    else:
        bpy.ops.mesh.primitive_cone_add(
            vertices=vertices,
            radius1=radius,
            radius2=radius_top,
            depth=depth,
            location=location,
            rotation=rotation,
        )
    obj = bpy.context.object
    obj.name = name
    apply_transform(obj)
    add_bevel(obj, bevel_width)
    apply_material(obj, mat)
    return obj


def add_sphere(name, location, radius, mat, segments=16, rings=8, scale=(1.0, 1.0, 1.0)):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments,
        ring_count=rings,
        radius=radius,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    apply_transform(obj)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    apply_material(obj, mat)
    return obj


def add_ico_sphere(name, location, radius, mat, subdivisions=2, scale=(1.0, 1.0, 1.0)):
    bpy.ops.mesh.primitive_ico_sphere_add(
        subdivisions=subdivisions,
        radius=radius,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    apply_transform(obj)
    apply_material(obj, mat)
    return obj


def add_torus(name, location, major_radius, minor_radius, mat, rotation=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_radius,
        minor_radius=minor_radius,
        major_segments=20,
        minor_segments=6,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.object
    obj.name = name
    apply_transform(obj)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    apply_material(obj, mat)
    return obj


def add_beam(name, start, end, radius, mat, vertices=8):
    start_vector = Vector(start)
    end_vector = Vector(end)
    direction = end_vector - start_vector
    midpoint = (start_vector + end_vector) * 0.5
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=direction.length,
        location=midpoint,
    )
    obj = bpy.context.object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0.0, 0.0, 1.0)).rotation_difference(direction.normalized())
    apply_transform(obj)
    apply_material(obj, mat)
    return obj


def add_extruded_wall(name, points_xz, y_front, y_back, mat, bevel_width=0.0):
    count = len(points_xz)
    vertices = [(x, y_front, z) for x, z in points_xz] + [(x, y_back, z) for x, z in points_xz]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        next_index = (index + 1) % count
        faces.append((index, next_index, count + next_index, count + index))
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    add_bevel(obj, bevel_width)
    apply_material(obj, mat)
    return obj


def add_flared_roof(name, width, depth, base_z, peak_z, mat, ridge_mat):
    half_width = width * 0.5
    half_depth = depth * 0.5
    levels = [
        (half_width, half_depth, base_z, 0.38),
        (half_width * 0.67, half_depth * 0.66, base_z + (peak_z - base_z) * 0.31, 0.10),
        (half_width * 0.37, half_depth * 0.36, base_z + (peak_z - base_z) * 0.67, 0.0),
        (max(0.10, width * 0.035), max(0.07, depth * 0.035), peak_z, 0.0),
    ]
    ring_size = 8
    vertices = []
    for level_width, level_depth, z_value, corner_lift in levels:
        vertices.extend(
            [
                (-level_width, -level_depth, z_value + corner_lift),
                (0.0, -level_depth, z_value + corner_lift * 0.12),
                (level_width, -level_depth, z_value + corner_lift),
                (level_width, 0.0, z_value + corner_lift * 0.12),
                (level_width, level_depth, z_value + corner_lift),
                (0.0, level_depth, z_value + corner_lift * 0.12),
                (-level_width, level_depth, z_value + corner_lift),
                (-level_width, 0.0, z_value + corner_lift * 0.12),
            ]
        )
    faces = []
    for level_index in range(len(levels) - 1):
        current = level_index * ring_size
        following = (level_index + 1) * ring_size
        for side in range(ring_size):
            next_side = (side + 1) % ring_size
            faces.append(
                (
                    current + side,
                    current + next_side,
                    following + next_side,
                    following + side,
                )
            )
    top_start = (len(levels) - 1) * ring_size
    faces.append(tuple(range(top_start, top_start + ring_size)))
    bottom_end = ring_size
    faces.append(tuple(reversed(range(bottom_end))))
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    roof = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(roof)
    bpy.context.view_layer.objects.active = roof
    roof.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    roof.select_set(False)
    apply_material(roof, mat)

    top_center = (0.0, 0.0, peak_z)
    for corner_x, corner_y in ((-half_width, -half_depth), (half_width, -half_depth), (half_width, half_depth), (-half_width, half_depth)):
        add_beam(
            name + "Hip",
            (corner_x, corner_y, base_z + 0.38),
            top_center,
            0.055,
            ridge_mat,
            8,
        )
    rib_count = max(5, int(width / 0.55))
    for index in range(rib_count + 1):
        fraction = index / rib_count
        x_value = -half_width * 0.82 + half_width * 1.64 * fraction
        start = (x_value, -half_depth * 0.82, base_z + 0.06)
        end = (x_value * 0.12, -0.05, peak_z - 0.02)
        add_beam(name + "FrontRib", start, end, 0.038, ridge_mat, 7)
    return roof


def add_tile_cap(name, center_x, width, y_center, depth, z_value, tile_mat, ridge_mat):
    add_box(name, (center_x, y_center, z_value), (width, depth, 0.11), tile_mat, 0.025)
    ridge_count = max(3, int(width / 0.23))
    for index in range(ridge_count):
        x_value = center_x - width * 0.5 + (index + 0.5) * width / ridge_count
        add_cylinder(
            name + "Tile",
            (x_value, y_center, z_value + 0.075),
            0.045,
            depth * 0.96,
            ridge_mat,
            vertices=10,
            rotation=(math.radians(90.0), 0.0, 0.0),
        )


def add_window(name, x_value, z_value, width, height, y_front, wood, wood_dark, pane, bar_mat):
    frame_depth = 0.12
    add_box(name + "Frame", (x_value, y_front - 0.02, z_value), (width + 0.20, frame_depth, height + 0.20), wood_dark, 0.025)
    add_box(name + "Pane", (x_value, y_front - 0.09, z_value), (width, 0.07, height), pane)
    for x_fraction in (-0.5, -0.17, 0.17, 0.5):
        add_box(
            name + "Bar",
            (x_value + width * x_fraction, y_front - 0.145, z_value),
            (0.045, 0.055, height),
            bar_mat,
        )
    for z_fraction in (-0.32, 0.0, 0.32):
        add_box(
            name + "Rail",
            (x_value, y_front - 0.145, z_value + height * z_fraction),
            (width, 0.055, 0.045),
            bar_mat,
        )
    add_tile_cap(
        name + "Eave",
        x_value,
        width + 0.45,
        y_front - 0.10,
        0.34,
        z_value + height * 0.5 + 0.20,
        bar_mat,
        bar_mat,
    )


def export_asset(stem):
    os.makedirs(MODEL_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)
    blend_path = os.path.join(BLEND_DIR, stem + ".blend")
    glb_path = os.path.join(MODEL_DIR, stem + ".glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        export_apply=True,
        export_materials="EXPORT",
    )
    print("EXPORTED", blend_path, glb_path)


def join_meshes(result_name, excluded=None):
    excluded = excluded or set()
    objects = [
        obj
        for obj in bpy.context.scene.objects
        if obj.type == "MESH" and obj.name not in excluded
    ]
    if not objects:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    active = objects[0]
    bpy.context.view_layer.objects.active = active
    bpy.ops.object.join()
    active.name = result_name
    active.data.name = result_name + "Mesh"
    active.select_set(False)
    return active


def build_traffic_light():
    reset_scene()
    blue = material("TrafficBlue", (0.16, 0.43, 0.73), 0.38, 0.04)
    blue_light = material("TrafficBlueLight", (0.31, 0.60, 0.86), 0.34, 0.03)
    purple = material("TrafficPurple", (0.22, 0.18, 0.42), 0.42, 0.05)
    purple_light = material("TrafficPurpleLight", (0.39, 0.37, 0.58), 0.48, 0.02)
    stone = material("TrafficBaseDark", (0.24, 0.27, 0.34), 0.62)
    red = material("RedLensMaterial", (1.0, 0.04, 0.09), 0.22, 0.0, (1.0, 0.03, 0.07), 4.2)
    amber = material("AmberLensMaterial", (1.0, 0.60, 0.04), 0.22, 0.0, (1.0, 0.48, 0.02), 3.8)
    green = material("GreenLensMaterial", (0.08, 1.0, 0.19), 0.22, 0.0, (0.08, 1.0, 0.18), 4.1)
    lens_dark = material("LensHoneycomb", (0.08, 0.05, 0.06), 0.38)

    tile_size = 0.49
    for row in range(-2, 2):
        for column in range(-2, 2):
            tile_mat = purple if (row + column) % 2 == 0 else purple_light
            add_box(
                "BaseTile",
                (column * (tile_size + 0.025) + tile_size * 0.5, row * (tile_size + 0.025) + tile_size * 0.5, 0.11),
                (tile_size, tile_size, 0.22),
                tile_mat,
                0.055,
            )
    add_box("BasePlate", (0.0, 0.0, 0.27), (1.42, 1.42, 0.14), blue_light, 0.07)
    for x_value in (-0.52, 0.52):
        for y_value in (-0.52, 0.52):
            add_sphere("BaseBolt", (x_value, y_value, 0.37), 0.095, blue_light, 12, 6, (1.0, 1.0, 0.45))
    add_cylinder("Pedestal", (0.0, 0.0, 0.82), 0.52, 0.90, blue, 20, bevel_width=0.045, radius_top=0.32)
    add_cylinder("Pole", (0.0, 0.0, 2.20), 0.18, 2.05, purple, 20, bevel_width=0.035)
    add_box("Housing", (0.0, 0.0, 4.05), (1.58, 0.92, 3.24), blue, 0.18)

    lamp_specs = (
        ("RedLens", 4.94, red),
        ("AmberLens", 4.05, amber),
        ("GreenLens", 3.16, green),
    )
    for lamp_name, z_value, lamp_mat in lamp_specs:
        add_cylinder(
            lamp_name + "Hood",
            (0.0, -0.57, z_value),
            0.43,
            0.34,
            purple,
            20,
            (math.radians(90.0), 0.0, 0.0),
            0.04,
        )
        add_torus(
            lamp_name + "Rim",
            (0.0, -0.77, z_value),
            0.34,
            0.055,
            purple_light,
            (math.radians(90.0), 0.0, 0.0),
        )
        lens = add_sphere(lamp_name, (0.0, -0.805, z_value), 0.305, lamp_mat, 18, 10, (1.0, 0.34, 1.0))
        # Small raised cells make the three convex lenses read as traffic-light glass.
        dot_offsets = (
            (0.0, 0.0),
            (-0.13, 0.0),
            (0.13, 0.0),
            (-0.065, 0.11),
            (0.065, 0.11),
            (-0.065, -0.11),
            (0.065, -0.11),
        )
        for dot_x, dot_z in dot_offsets:
            dot = add_sphere(
                lamp_name + "Cell",
                (dot_x, -0.918, z_value + dot_z),
                0.052,
                lens_dark,
                10,
                5,
                (1.0, 0.16, 1.0),
            )
            dot.parent = lens
            dot.matrix_parent_inverse = lens.matrix_world.inverted()
    protected_lenses = set()
    for obj in bpy.context.scene.objects:
        if obj.name in {"RedLens", "AmberLens", "GreenLens"} or "LensCell" in obj.name:
            protected_lenses.add(obj.name)
    join_meshes("TrafficLightBody", protected_lenses)
    export_asset("traffic_light")


def build_fuzhou_wall_house():
    reset_scene()
    wall = material("FuzhouPlasterWhite", (0.86, 0.86, 0.82), 0.92)
    wall_shadow = material("FuzhouPlasterEdge", (0.72, 0.73, 0.70), 0.94)
    tile = material("FuzhouRoofCharcoal", (0.055, 0.062, 0.066), 0.72)
    tile_light = material("FuzhouRoofRidge", (0.18, 0.20, 0.21), 0.62)
    wood = material("FuzhouRedWood", (0.34, 0.085, 0.045), 0.62)
    wood_dark = material("FuzhouDarkWood", (0.19, 0.045, 0.025), 0.70)
    wood_bar = material("FuzhouLattice", (0.42, 0.13, 0.07), 0.60)
    pane = material("FuzhouWindowPane", (0.025, 0.035, 0.04), 0.30)
    stone = material("FuzhouStoneBase", (0.24, 0.27, 0.28), 0.88)
    gold = material("FuzhouBrass", (0.78, 0.48, 0.10), 0.34, 0.58)

    add_box("StonePlinth", (0.0, 0.0, 0.23), (8.68, 3.08, 0.46), stone, 0.08)
    silhouette = [
        (-4.20, 0.42),
        (-4.20, 2.85),
        (-4.02, 3.12),
        (-3.50, 3.12),
        (-3.50, 3.72),
        (-2.88, 3.72),
        (-2.88, 4.25),
        (-1.82, 4.25),
        (-1.82, 5.05),
        (1.82, 5.05),
        (1.82, 4.25),
        (2.88, 4.25),
        (2.88, 3.72),
        (3.50, 3.72),
        (3.50, 3.12),
        (4.02, 3.12),
        (4.20, 2.85),
        (4.20, 0.42),
    ]
    add_extruded_wall("SteppedMaqueWall", silhouette, -1.45, 1.45, wall, 0.04)

    # Dark tiled caps define every step of the characteristic gable silhouette.
    cap_specs = (
        (-3.86, 0.72, 3.22),
        (-3.19, 0.58, 3.82),
        (-2.36, 0.98, 4.35),
        (0.0, 3.86, 5.13),
        (2.36, 0.98, 4.35),
        (3.19, 0.58, 3.82),
        (3.86, 0.72, 3.22),
    )
    for index, (x_value, width, z_value) in enumerate(cap_specs):
        add_tile_cap(
            "GableCap%d" % index,
            x_value,
            width,
            0.0,
            1.88,
            z_value,
            tile,
            tile_light,
        )

    # A projecting central hall roof anchors the facade and recreates the reference's
    # black tiled roof over red timberwork.
    add_box("HallRoof", (0.0, -1.73, 3.67), (4.72, 0.48, 0.18), tile, 0.04)
    for x_index in range(-9, 10):
        add_cylinder(
            "HallRoofTile",
            (x_index * 0.245, -1.73, 3.80),
            0.045,
            0.50,
            tile_light,
            10,
            (math.radians(90.0), 0.0, 0.0),
        )
    add_box("HallTimberBeam", (0.0, -1.56, 3.28), (4.05, 0.24, 0.28), wood_dark, 0.03)
    for x_value in (-1.45, -0.48, 0.48, 1.45):
        add_box("HallBracket", (x_value, -1.61, 3.06), (0.16, 0.25, 0.48), wood, 0.025)

    add_box("DoorFrame", (0.0, -1.56, 1.65), (1.95, 0.16, 2.38), wood_dark, 0.04)
    for side in (-1.0, 1.0):
        add_box(
            "DoorLeaf",
            (side * 0.43, -1.67, 1.57),
            (0.78, 0.10, 2.02),
            wood,
            0.03,
        )
        add_sphere("DoorKnob", (side * 0.10, -1.75, 1.48), 0.075, gold, 12, 6, (1.0, 0.55, 1.0))
    add_box("DoorLintel", (0.0, -1.67, 2.75), (2.18, 0.23, 0.20), wood_dark, 0.03)

    for x_value in (-2.38, 0.0, 2.38):
        add_window(
            "UpperWindow",
            x_value,
            2.63,
            1.10,
            0.68,
            -1.49,
            wood,
            wood_dark,
            pane,
            wood_bar,
        )
    for x_value in (-2.63, 2.63):
        add_window(
            "LowerWindow",
            x_value,
            1.52,
            0.76,
            0.90,
            -1.49,
            wood,
            wood_dark,
            pane,
            wood_bar,
        )

    join_meshes("FuzhouWallHouse")
    export_asset("fuzhou_wall_house")


def build_fuzhou_pavilion():
    reset_scene()
    wall = material("PavilionWhite", (0.88, 0.88, 0.84), 0.92)
    stone = material("PavilionStone", (0.36, 0.38, 0.39), 0.90)
    tile = material("PavilionRoof", (0.05, 0.058, 0.062), 0.70)
    tile_light = material("PavilionRidge", (0.18, 0.20, 0.21), 0.60)
    wood = material("PavilionRedWood", (0.37, 0.075, 0.035), 0.56)
    wood_dark = material("PavilionDeepRed", (0.20, 0.035, 0.02), 0.66)
    warm = material("PavilionLantern", (1.0, 0.40, 0.08), 0.32, 0.0, (1.0, 0.28, 0.04), 3.4)
    brass = material("PavilionFinial", (0.66, 0.42, 0.11), 0.32, 0.70)

    add_box("PavilionPlinth", (0.0, 0.0, 0.22), (3.25, 3.05, 0.44), stone, 0.08)
    add_box("PavilionFloor", (0.0, 0.0, 0.51), (2.92, 2.72, 0.20), wood_dark, 0.04)
    add_box("PavilionStep", (0.0, -1.58, 0.23), (1.55, 0.48, 0.34), stone, 0.04)
    for x_value in (-1.25, 1.25):
        for y_value in (-1.10, 1.10):
            add_box("ColumnFooting", (x_value, y_value, 0.68), (0.37, 0.37, 0.25), stone, 0.055)
            add_cylinder(
                "RedColumn",
                (x_value, y_value, 1.88),
                0.115,
                2.48,
                wood,
                14,
                bevel_width=0.025,
            )
            add_box("ColumnCapital", (x_value, y_value, 3.08), (0.34, 0.34, 0.18), wood_dark, 0.035)

    for z_value in (0.94, 2.74):
        add_beam("FrontBeam", (-1.42, -1.16, z_value), (1.42, -1.16, z_value), 0.075, wood_dark)
        add_beam("BackBeam", (-1.42, 1.16, z_value), (1.42, 1.16, z_value), 0.075, wood_dark)
        add_beam("LeftBeam", (-1.31, -1.16, z_value), (-1.31, 1.16, z_value), 0.075, wood_dark)
        add_beam("RightBeam", (1.31, -1.16, z_value), (1.31, 1.16, z_value), 0.075, wood_dark)
    for side in (-1.0, 1.0):
        add_beam("SideRail", (side * 1.26, -1.07, 1.18), (side * 1.26, 1.07, 1.18), 0.055, wood)
    add_beam("BackRail", (-1.18, 1.07, 1.18), (1.18, 1.07, 1.18), 0.055, wood)
    for x_value in (-0.90, -0.45, 0.0, 0.45, 0.90):
        add_beam("BackRailPost", (x_value, 1.07, 1.18), (x_value, 1.07, 0.68), 0.045, wood)
    for side in (-1.0, 1.0):
        for y_value in (-0.58, 0.0, 0.58):
            add_beam("SideRailPost", (side * 1.26, y_value, 1.18), (side * 1.26, y_value, 0.68), 0.045, wood)
    add_box("BackScreen", (0.0, 1.15, 1.78), (2.26, 0.12, 1.42), wood_dark, 0.035)
    for x_value in (-0.88, -0.44, 0.0, 0.44, 0.88):
        add_box("BackScreenSlat", (x_value, 1.05, 1.78), (0.12, 0.10, 1.18), wood, 0.025)

    add_flared_roof("PavilionRoof", 4.18, 3.82, 3.18, 4.63, tile, tile_light)
    add_cylinder("RoofFinialStem", (0.0, 0.0, 4.77), 0.085, 0.35, brass, 12)
    add_sphere("RoofFinial", (0.0, 0.0, 4.98), 0.16, brass, 14, 7, (1.0, 1.0, 1.25))
    for x_value in (-1.22, 1.22):
        add_beam("LanternCord", (x_value, -1.18, 2.96), (x_value, -1.18, 2.53), 0.025, wood_dark, 8)
        add_sphere("Lantern", (x_value, -1.18, 2.31), 0.19, warm, 14, 7, (1.0, 1.0, 1.25))
        add_cylinder("LanternCapTop", (x_value, -1.18, 2.54), 0.12, 0.09, brass, 12)
        add_cylinder("LanternCapBottom", (x_value, -1.18, 2.08), 0.11, 0.08, brass, 12)
    join_meshes("FuzhouPavilion")
    export_asset("fuzhou_pavilion")


def build_fuzhou_gateway():
    reset_scene()
    stone = material("GatewayStone", (0.30, 0.32, 0.33), 0.90)
    tile = material("GatewayRoof", (0.045, 0.052, 0.058), 0.72)
    tile_light = material("GatewayRidge", (0.18, 0.20, 0.22), 0.60)
    wood = material("GatewayRedWood", (0.38, 0.075, 0.035), 0.58)
    wood_dark = material("GatewayDeepRed", (0.19, 0.035, 0.022), 0.68)
    plaque = material("GatewayPlaque", (0.06, 0.14, 0.16), 0.42, 0.12)
    gold = material("GatewayGold", (0.86, 0.55, 0.12), 0.32, 0.58)

    column_x_positions = (-6.55, -3.25, 3.25, 6.55)
    for x_value in column_x_positions:
        add_box("GatewayFooting", (x_value, 0.0, 0.32), (0.58, 0.58, 0.64), stone, 0.08)
        add_cylinder("GatewayColumn", (x_value, 0.0, 2.20), 0.19, 3.15, wood, 16, bevel_width=0.035)
        add_box("GatewayCapital", (x_value, 0.0, 3.76), (0.58, 0.58, 0.26), wood_dark, 0.055)

    add_box("GatewayTopBeam", (0.0, 0.0, 3.73), (13.75, 0.46, 0.38), wood_dark, 0.07)
    add_box("GatewayLowerBeam", (0.0, -0.03, 3.28), (13.55, 0.34, 0.25), wood, 0.055)
    for x_value in (-5.5, -4.4, -2.2, -1.1, 0.0, 1.1, 2.2, 4.4, 5.5):
        add_box("GatewayBracket", (x_value, -0.20, 3.48), (0.16, 0.32, 0.55), wood, 0.035)
    add_flared_roof("GatewayRoof", 14.75, 2.32, 3.87, 5.08, tile, tile_light)
    add_box("GatewayPlaqueFrame", (0.0, -0.66, 3.57), (2.72, 0.18, 0.82), gold, 0.06)
    add_box("GatewayPlaque", (0.0, -0.77, 3.57), (2.42, 0.10, 0.58), plaque, 0.04)
    for x_value in (-0.72, 0.0, 0.72):
        add_box("GatewayPlaqueGlyph", (x_value, -0.84, 3.57), (0.28, 0.05, 0.28), gold, 0.025)
    join_meshes("FuzhouGateway")
    export_asset("fuzhou_gateway")


def build_heart_tree():
    reset_scene()
    trunk = material("HeartTreeTrunk", (0.16, 0.075, 0.025), 0.92)
    trunk_light = material("HeartTreeBarkHighlight", (0.27, 0.13, 0.045), 0.88)
    leaf_dark = material("HeartTreeLeafDark", (0.035, 0.30, 0.105), 0.90)
    leaf_mid = material("HeartTreeLeafMid", (0.07, 0.48, 0.15), 0.88)
    leaf_bright = material("HeartTreeLeafBright", (0.16, 0.68, 0.20), 0.84)
    leaf_light = material("HeartTreeLeafLight", (0.36, 0.82, 0.25), 0.82)
    stone = material("HeartTreePlanterStone", (0.18, 0.23, 0.27), 0.86)
    soil = material("HeartTreeSoil", (0.08, 0.055, 0.028), 0.98)
    gold = material("HeartTreeLanternGold", (0.86, 0.48, 0.08), 0.32, 0.58)
    lantern = material(
        "HeartTreeLantern",
        (1.0, 0.15, 0.08),
        0.32,
        0.0,
        (1.0, 0.08, 0.025),
        4.0,
    )
    fairy_light = material(
        "HeartTreeFairyLight",
        (1.0, 0.68, 0.16),
        0.24,
        0.0,
        (1.0, 0.45, 0.07),
        4.6,
    )

    add_cylinder("HeartTreePlanter", (0.0, 0.0, 0.16), 1.24, 0.32, stone, 20, bevel_width=0.06)
    add_cylinder("HeartTreeSoil", (0.0, 0.0, 0.34), 1.02, 0.12, soil, 20)
    add_cylinder(
        "HeartTreeTrunk",
        (0.0, 0.0, 1.48),
        0.52,
        2.22,
        trunk,
        14,
        bevel_width=0.07,
        radius_top=0.34,
    )
    add_beam("HeartTreeRootL", (-0.30, 0.0, 0.58), (-0.88, -0.16, 0.38), 0.13, trunk_light, 9)
    add_beam("HeartTreeRootR", (0.30, 0.0, 0.58), (0.90, 0.12, 0.38), 0.13, trunk_light, 9)
    add_beam("HeartTreeBranchL", (-0.18, 0.0, 2.32), (-1.38, 0.0, 4.15), 0.21, trunk, 10)
    add_beam("HeartTreeBranchR", (0.18, 0.0, 2.32), (1.38, 0.0, 4.15), 0.21, trunk, 10)
    add_beam("HeartTreeBranchCenter", (0.0, 0.0, 2.28), (0.0, -0.08, 3.72), 0.19, trunk_light, 10)

    canopy_base = [
        ("HeartLobeL", (-1.38, 0.0, 5.72), 1.68, leaf_dark, (1.12, 1.0, 1.12)),
        ("HeartLobeR", (1.38, 0.0, 5.72), 1.68, leaf_dark, (1.12, 1.0, 1.12)),
        ("HeartPoint", (0.0, 0.0, 3.78), 1.74, leaf_mid, (1.12, 1.0, 1.16)),
        ("HeartSideL", (-2.04, 0.0, 4.42), 1.30, leaf_mid, (1.05, 1.0, 1.08)),
        ("HeartSideR", (2.04, 0.0, 4.42), 1.30, leaf_mid, (1.05, 1.0, 1.08)),
    ]
    for name, location, radius, mat, scale in canopy_base:
        add_ico_sphere(name, location, radius, mat, 2, scale)

    canopy_details = [
        ((-2.35, -0.20, 6.76), 0.73, leaf_bright),
        ((-1.28, -0.42, 7.22), 0.80, leaf_light),
        ((-0.25, -0.56, 6.85), 0.54, leaf_mid),
        ((1.18, -0.42, 7.26), 0.82, leaf_bright),
        ((2.30, -0.22, 6.68), 0.72, leaf_mid),
        ((-3.00, -0.18, 5.48), 0.67, leaf_mid),
        ((-3.15, -0.32, 4.52), 0.70, leaf_bright),
        ((3.05, -0.16, 5.50), 0.68, leaf_light),
        ((3.20, -0.30, 4.48), 0.72, leaf_mid),
        ((-2.32, -0.56, 3.70), 0.66, leaf_bright),
        ((2.30, -0.52, 3.68), 0.68, leaf_light),
        ((0.0, -0.72, 2.42), 0.63, leaf_mid),
        ((-1.05, -0.80, 2.82), 0.52, leaf_light),
        ((1.08, -0.78, 2.84), 0.55, leaf_bright),
        ((-1.86, -1.24, 5.64), 0.50, leaf_light),
        ((-0.62, -1.44, 5.34), 0.50, leaf_mid),
        ((0.62, -1.42, 5.68), 0.55, leaf_light),
        ((1.78, -1.22, 5.10), 0.55, leaf_mid),
        ((-1.24, -1.42, 4.34), 0.53, leaf_bright),
        ((0.18, -1.50, 3.92), 0.58, leaf_light),
        ((1.34, -1.36, 4.20), 0.52, leaf_mid),
        ((-2.18, -1.08, 4.54), 0.49, leaf_mid),
        ((2.18, -1.04, 4.58), 0.48, leaf_bright),
    ]
    for index, (location, radius, mat) in enumerate(canopy_details):
        add_ico_sphere("HeartLeaf%02d" % index, location, radius, mat, 1)

    lantern_specs = [
        (-2.22, -1.18, 2.92),
        (-1.10, -1.38, 2.62),
        (0.0, -1.46, 2.44),
        (1.12, -1.34, 2.68),
        (2.20, -1.10, 3.02),
    ]
    for index, (x_value, y_value, z_value) in enumerate(lantern_specs):
        add_beam(
            "HeartLanternCord%02d" % index,
            (x_value, y_value, z_value + 0.48),
            (x_value, y_value, z_value + 0.20),
            0.022,
            trunk,
            7,
        )
        add_sphere(
            "HeartLantern%02d" % index,
            (x_value, y_value, z_value),
            0.17,
            lantern,
            12,
            6,
            (1.0, 1.0, 1.22),
        )
        add_cylinder("HeartLanternCap%02d" % index, (x_value, y_value, z_value + 0.20), 0.105, 0.075, gold, 10)
        add_cylinder("HeartLanternBase%02d" % index, (x_value, y_value, z_value - 0.19), 0.095, 0.065, gold, 10)

    fairy_specs = [
        (-2.48, -1.22, 5.86),
        (-1.62, -1.55, 6.42),
        (-0.72, -1.65, 5.92),
        (0.02, -1.68, 5.20),
        (0.78, -1.62, 6.18),
        (1.64, -1.50, 6.34),
        (2.48, -1.18, 5.76),
        (-0.42, -1.72, 4.54),
        (0.82, -1.62, 4.74),
    ]
    for index, location in enumerate(fairy_specs):
        add_sphere("HeartFairyLight%02d" % index, location, 0.065, fairy_light, 8, 4)

    join_meshes("FuzhouHeartTree")
    export_asset("heart_tree")


def build_wood_doll():
    reset_scene()
    skin = material("DollSkin", (0.95, 0.67, 0.47), 0.76)
    skin_light = material("DollSkinLight", (1.0, 0.76, 0.56), 0.72)
    blush = material("DollBlush", (0.95, 0.36, 0.34), 0.78)
    orange = material("DollPinaforeOrange", (0.98, 0.34, 0.055), 0.62)
    orange_light = material("DollPinaforePleat", (1.0, 0.47, 0.08), 0.58)
    yellow = material("DollShirtYellow", (1.0, 0.68, 0.045), 0.64)
    yellow_light = material("DollShirtCollar", (1.0, 0.82, 0.14), 0.60)
    white = material("DollSockWhite", (0.93, 0.94, 0.93), 0.82)
    base_white = material("DollBaseWhite", (0.83, 0.86, 0.91), 0.72)
    black = material("DollHairBlack", (0.035, 0.028, 0.035), 0.58)
    shoe = material("DollShoeBlack", (0.018, 0.018, 0.022), 0.42)
    purple = material("DollHairTie", (0.34, 0.12, 0.42), 0.48)
    lip = material("DollLips", (0.78, 0.045, 0.055), 0.52)

    # The skirt is wider at the hem, matching the reference toy's pleated
    # orange pinafore while keeping the silhouette low-poly.
    skirt = add_cylinder(
        "DollSkirt",
        (0.0, 0.0, 1.72),
        0.84,
        1.18,
        orange,
        14,
        bevel_width=0.035,
        radius_top=0.48,
    )
    skirt.scale.y = 0.76
    apply_transform(skirt)
    for index, x_value in enumerate((-0.49, -0.30, -0.10, 0.10, 0.30, 0.49)):
        pleat_height = 0.92 - abs(x_value) * 0.34
        add_box(
            "DollSkirtPleat%02d" % index,
            (x_value, -0.47 + abs(x_value) * 0.20, 1.76),
            (0.055, 0.045, pleat_height),
            orange_light,
            0.02,
        )

    add_box("DollTorsoTap", (0.0, 0.0, 2.36), (1.02, 0.58, 0.86), orange, 0.16)
    add_box("DollShirtYoke", (0.0, 0.0, 2.72), (1.10, 0.64, 0.27), yellow, 0.12)
    add_cylinder("DollWaistband", (0.0, 0.0, 2.10), 0.49, 0.13, orange_light, 16, bevel_width=0.035)
    add_torus("DollCollar", (0.0, -0.01, 2.89), 0.27, 0.075, yellow_light)
    add_cylinder("DollNeck", (0.0, 0.0, 3.02), 0.23, 0.30, skin, 14, bevel_width=0.025)

    for side in (-1.0, 1.0):
        side_name = "L" if side < 0.0 else "R"
        add_sphere(
            "DollSleeve" + side_name,
            (side * 0.65, 0.0, 2.53),
            0.28,
            yellow,
            14,
            7,
            (1.0, 0.92, 0.86),
        )
        add_beam(
            "DollArmUpper" + side_name,
            (side * 0.70, 0.0, 2.42),
            (side * 0.91, -0.035, 1.92),
            0.125,
            skin,
            10,
        )
        add_beam(
            "DollArmLower" + side_name,
            (side * 0.91, -0.035, 1.92),
            (side * 1.04, -0.10, 1.55),
            0.115,
            skin_light,
            10,
        )
        add_ico_sphere(
            "DollHand" + side_name,
            (side * 1.08, -0.12, 1.46),
            0.16,
            skin_light,
            1,
            (1.0, 0.72, 1.05),
        )

        add_cylinder(
            "DollSock" + side_name,
            (side * 0.31, 0.0, 0.91),
            0.155,
            1.03,
            white,
            12,
            bevel_width=0.025,
        )
        add_sphere(
            "DollShoe" + side_name,
            (side * 0.31, -0.155, 0.34),
            0.24,
            shoe,
            14,
            7,
            (1.02, 1.38, 0.62),
        )
        add_cylinder(
            "DollSockRib" + side_name,
            (side * 0.31, 0.0, 1.38),
            0.17,
            0.10,
            white,
            12,
            bevel_width=0.02,
        )

    add_box("DollToyBase", (0.0, 0.0, 0.12), (2.24, 1.36, 0.22), base_white, 0.18)
    add_box("DollBaseInset", (0.0, -0.03, 0.245), (1.72, 1.04, 0.07), white, 0.12)

    add_sphere(
        "DollHead",
        (0.0, 0.0, 3.55),
        0.57,
        skin_light,
        18,
        10,
        (0.96, 0.88, 1.06),
    )
    for side in (-1.0, 1.0):
        add_sphere(
            "DollEar",
            (side * 0.55, 0.0, 3.50),
            0.13,
            skin,
            12,
            6,
            (0.72, 0.5, 1.0),
        )

    # Black bob haircut, short fringe and two tied side pigtails.
    add_sphere(
        "DollHairCap",
        (0.0, 0.075, 3.79),
        0.59,
        black,
        18,
        10,
        (1.03, 0.94, 0.80),
    )
    for x_value in (-0.37, -0.18, 0.0, 0.18, 0.37):
        add_sphere(
            "DollFringe",
            (x_value, -0.44, 3.91 - abs(x_value) * 0.08),
            0.17,
            black,
            12,
            6,
            (1.0, 0.62, 0.78),
        )
    for side in (-1.0, 1.0):
        add_sphere(
            "DollHairTie",
            (side * 0.61, 0.03, 3.25),
            0.12,
            purple,
            12,
            6,
            (1.0, 0.9, 1.0),
        )
        add_ico_sphere(
            "DollPigtailA",
            (side * 0.76, 0.05, 3.17),
            0.19,
            black,
            1,
            (0.82, 0.86, 1.16),
        )
        add_ico_sphere(
            "DollPigtailB",
            (side * 0.86, 0.03, 3.02),
            0.15,
            black,
            1,
            (0.72, 0.82, 1.25),
        )

    for side in (-1.0, 1.0):
        add_sphere(
            "DollEye",
            (side * 0.20, -0.515, 3.58),
            0.070,
            black,
            12,
            6,
            (0.88, 0.34, 1.18),
        )
        add_box(
            "DollBrow",
            (side * 0.20, -0.535, 3.73),
            (0.19, 0.026, 0.035),
            black,
            0.012,
        )
        add_sphere(
            "DollBlush",
            (side * 0.34, -0.475, 3.40),
            0.095,
            blush,
            12,
            5,
            (1.0, 0.14, 0.62),
        )
    add_sphere("DollNose", (0.0, -0.585, 3.44), 0.055, skin, 10, 5, (0.75, 0.45, 0.9))
    add_sphere("DollMouth", (0.0, -0.575, 3.27), 0.095, lip, 12, 5, (1.25, 0.16, 0.42))

    join_meshes("WoodDoll")
    export_asset("wood_doll")


def build_spike_trap():
    reset_scene()
    base = material("SpikeBaseIron", (0.11, 0.14, 0.18), 0.62, 0.42)
    plate = material("SpikePlateSteel", (0.28, 0.32, 0.36), 0.46, 0.62)
    spike = material("SpikeSteel", (0.42, 0.46, 0.5), 0.38, 0.72)
    warning = material("SpikeWarningRed", (0.95, 0.16, 0.08), 0.46, 0.18)
    yellow = material("SpikeWarningYellow", (1.0, 0.66, 0.08), 0.48, 0.12)

    add_box("SpikeTrapBase", (0.0, 0.0, 0.08), (1.28, 1.28, 0.16), base, 0.09)
    add_box("SpikeTrapPlate", (0.0, 0.0, 0.19), (0.94, 0.94, 0.08), plate, 0.06)
    for x_value in (-0.45, 0.45):
        add_box(
            "SpikeCornerMarker",
            (x_value, -0.48, 0.23),
            (0.28, 0.12, 0.07),
            yellow if x_value < 0.0 else warning,
            0.025,
        )
    for x_value in (-0.29, 0.29):
        for y_value in (-0.29, 0.29):
            add_cylinder(
                "SpikeShaft",
                (x_value, y_value, 0.50),
                0.25,
                0.68,
                spike,
                4,
                rotation=(0.0, 0.0, math.radians(45.0)),
                radius_top=0.0,
            )
            add_cylinder(
                "SpikeTip",
                (x_value, y_value, 0.86),
                0.115,
                0.28,
                warning,
                4,
                rotation=(0.0, 0.0, math.radians(45.0)),
                radius_top=0.0,
            )
    join_meshes("SpikeTrap")
    export_asset("spike_trap")


def build_rolling_barrel():
    reset_scene()
    wood = material("BarrelWood", (0.42, 0.18, 0.055), 0.72)
    wood_light = material("BarrelWoodLight", (0.58, 0.27, 0.08), 0.68)
    wood_dark = material("BarrelWoodDark", (0.22, 0.075, 0.022), 0.82)
    hoop = material("BarrelHoop", (0.16, 0.18, 0.2), 0.34, 0.72)
    warn_red = material("BarrelWarnRed", (0.92, 0.12, 0.07), 0.48, 0.16)
    warn_yellow = material("BarrelWarnYellow", (1.0, 0.66, 0.08), 0.48, 0.14)

    add_cylinder("BarrelBody", (0.0, 0.0, 0.0), 0.50, 1.32, wood, 14, bevel_width=0.06)
    add_cylinder("BarrelEndA", (0.0, 0.0, 0.675), 0.43, 0.06, wood_light, 14, bevel_width=0.025)
    add_cylinder("BarrelEndB", (0.0, 0.0, -0.675), 0.43, 0.06, wood_dark, 14, bevel_width=0.025)
    for z_value in (-0.48, -0.20, 0.20, 0.48):
        add_cylinder(
            "BarrelHoop",
            (0.0, 0.0, z_value),
            0.525,
            0.095,
            hoop,
            14,
            bevel_width=0.018,
        )
    for index in range(8):
        angle = index * math.tau / 8.0
        x_value = math.cos(angle) * 0.495
        y_value = math.sin(angle) * 0.495
        add_beam(
            "BarrelStave%02d" % index,
            (x_value, y_value, -0.58),
            (x_value, y_value, 0.58),
            0.025,
            wood_light if index % 2 == 0 else wood_dark,
            6,
        )
    add_box("BarrelWarnPlate", (0.0, -0.525, 0.0), (0.34, 0.035, 0.43), warn_yellow, 0.035)
    add_box(
        "BarrelWarnMark",
        (0.0, -0.548, 0.0),
        (0.22, 0.022, 0.22),
        warn_red,
        0.025,
    )
    join_meshes("RollingBarrel")
    export_asset("rolling_barrel")


if __name__ == "__main__":
    build_traffic_light()
    build_fuzhou_wall_house()
    build_fuzhou_pavilion()
    build_fuzhou_gateway()
    build_heart_tree()
    build_wood_doll()
    build_spike_trap()
    build_rolling_barrel()
