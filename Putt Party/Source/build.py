"""Builds Putt Party's scene from scratch with umbara-cli.

    python Source/build.py [path/to/umbara-cli]

(or set UMBARA_CLI). Run it from anywhere: it works on the project it sits in. It

1. writes the collision meshes of each hole (Assets/Models/Collision/Hole N Walls.glb and
   Hole N Floor.glb): the kit's tiles merged, without the faces where two tiles meet, split
   into what the ball bounces off (walls, on the Default layer) and what it rolls on (floors,
   on the Floor layer, which the ball's layer doesn't collide with: Ball.luau holds it on
   them itself, so it never catches on the edges between the floor's triangles);
2. writes the course's data for the scripts (Assets/Scripts/Course.luau), the look
   (Assets/Settings/Post Process.upost, Assets/Materials/*.umat) and the kit's import
   settings (its models drawn with the toon material);
3. makes Assets/Scenes/Main.uscene again: the four holes, the park around them, the ball,
   the camera, the light, the effects and the game's scripts.

The course itself is in Source/course.py.
"""

import os
import shlex
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # no __pycache__ in the project

import course  # noqa: E402
import glb  # noqa: E402
import pictures  # noqa: E402

PROJECT = os.path.dirname(HERE)
ASSETS = os.path.join(PROJECT, "Assets")
KIT = "Models/Minigolf"
TILE = course.TILE
FLOOR = 0.063  # the kit's floor height, in its units

CLI = (sys.argv[1] if len(sys.argv) > 1 else None) or os.environ.get("UMBARA_CLI") or "umbara-cli"


def cli(*args, quiet=True, check=True):
    out = subprocess.run([CLI, *args], capture_output=True, text=True)
    if out.returncode != 0 and check:
        sys.stderr.write(out.stdout + out.stderr)
        raise SystemExit(f"umbara-cli {args[0]} failed")
    if not quiet:
        sys.stdout.write(out.stdout)
    return out.stdout


def write_text(rel, text):
    path = os.path.join(ASSETS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n", encoding="utf-8") as f:
        f.write(text)


def fmt(v):
    return f"{v:.4f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def vec(*v):
    return ",".join(fmt(float(x)) for x in v)


# ---------------------------------------------------------------- the course's geometry

def tile_world(hole, col, row, level):
    """Where a tile's origin is in the world."""
    ox, oz = hole["origin"]
    return (ox + col * TILE, level * TILE, oz + row * TILE)


def cell_center(hole, cell, level=0.0):
    x, _, z = tile_world(hole, cell[0], cell[1], level)
    return (x, (level + FLOOR) * TILE, z)


def collision_triangles(hole):
    """The hole's tiles' triangles in the hole's space (its origin at the hole's origin),
    without the vertical faces on a side another tile of the hole touches (where the ball
    would catch on the seam), nor the bottoms nobody sees."""
    cells = {(t[1], t[2]) for t in hole["tiles"]}
    out = []
    for piece, col, row, turn, level in hole["tiles"]:
        tris = glb.triangles(os.path.join(ASSETS, KIT, piece + ".glb"))
        for t in tris:
            # Bottom faces (y = 0, facing down): never touched.
            if all(abs(p[1]) < 1e-4 for p in t):
                continue
            # A face standing on the tile's edge, where a neighbour is: the seam.
            seam = False
            for axis, side in ((0, -0.5), (0, 0.5), (2, -0.5), (2, 0.5)):
                if all(abs(p[axis] - side) < 1e-3 for p in t):
                    # Which cell is on that side, once turned.
                    d = glb.turn_y((side * 2 if axis == 0 else 0, 0, side * 2 if axis == 2 else 0), turn)
                    neighbour = (col + round(d[0]), row + round(d[2]))
                    if neighbour in cells:
                        seam = True
            if seam:
                continue
            placed = []
            for p in t:
                q = glb.turn_y(p, turn)
                placed.append((
                    (q[0] + col) * TILE,
                    (q[1] + level) * TILE,
                    (q[2] + row) * TILE,
                ))
            out.append(tuple(placed))
    return out


# ---------------------------------------------------------------- generated assets

def facing_up(t):
    """How much a triangle faces up (its normal's y)."""
    a, b, c = t
    u = [b[k] - a[k] for k in range(3)]
    v = [c[k] - a[k] for k in range(3)]
    n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
    length = (n[0] ** 2 + n[1] ** 2 + n[2] ** 2) ** 0.5
    return n[1] / length if length > 0 else 0.0


def write_collision():
    folder = os.path.join(ASSETS, "Models", "Collision")
    os.makedirs(folder, exist_ok=True)
    for i, hole in enumerate(course.HOLES, 1):
        tris = collision_triangles(hole)
        floor = [t for t in tris if facing_up(t) > 0.7]
        walls = [t for t in tris if facing_up(t) <= 0.7]
        glb.write(os.path.join(folder, f"Hole {i} Floor.glb"), floor, f"hole{i}-floor")
        glb.write(os.path.join(folder, f"Hole {i} Walls.glb"), walls, f"hole{i}-walls")
        print(f"Hole {i}: {len(floor)} floor and {len(walls)} wall triangles")


def write_physics_layers():
    """The ball (layer 8) passes through the floors (layer 9): it's held on them by its
    script. Everything else collides as usual."""
    path = os.path.join(ASSETS, "Settings", "Physics.uphysics")
    text = open(path, encoding="utf-8").read()
    start = text.index("layer_collisions: [")
    end = text.index("],", start)
    every = 0xFFFFFFFF
    masks = [every] * 32
    masks[8] = every & ~(1 << 9)
    masks[9] = every & ~(1 << 8)
    body = "layer_collisions: [\n" + "".join(f"        {m},\n" for m in masks) + "    "
    text = text[:start] + body + text[end:]
    with open(path, "w", newline="\n", encoding="utf-8") as f:
        f.write(text)


def write_course_module():
    """Assets/Scripts/Course.luau: what the game needs to know of each hole."""
    lines = [
        "--!strict",
        "-- Made by Source/build.py from Source/course.py: edit those, not this.",
        "-- Each hole: its name and par, where the ball is teed (tee) and the cup (cup, the",
        "-- floor's height there), the middle of the hole and how far it reaches (for the",
        "-- cameras), and the lowest floor (below it, the ball is out).",
        "export type Hole = {",
        "\tname: string,",
        "\tpar: number,",
        "\ttee: vector,",
        "\tcup: vector,",
        "\tcenter: vector,",
        "\tradius: number,",
        "\tlow: number,",
        "\tmin: vector,",
        "\tmax: vector,",
        "}",
        "",
        "local Course: { holes: { Hole }, tile: number } = {",
        f"\ttile = {fmt(TILE)},",
        "\tholes = {",
    ]
    for hole in course.HOLES:
        tee = cell_center(hole, hole["tee"])
        cup = cell_center(hole, hole["cup"])
        xs = [tile_world(hole, t[1], t[2], 0)[0] for t in hole["tiles"]]
        zs = [tile_world(hole, t[1], t[2], 0)[2] for t in hole["tiles"]]
        lo = (min(xs) - TILE / 2, max(xs) + TILE / 2)
        lz = (min(zs) - TILE / 2, max(zs) + TILE / 2)
        center = ((lo[0] + lo[1]) / 2, 0.2, (lz[0] + lz[1]) / 2)
        radius = max(lo[1] - lo[0], lz[1] - lz[0]) / 2
        lines += [
            "\t\t{",
            f"\t\t\tname = {hole['name']!r},".replace("'", '"'),
            f"\t\t\tpar = {hole['par']},",
            f"\t\t\ttee = vector.create({vec(*tee)}),".replace(",", ", ").replace(",  ", ", "),
            f"\t\t\tcup = vector.create({vec(*cup)}),".replace(",", ", ").replace(",  ", ", "),
            f"\t\t\tcenter = vector.create({vec(*center)}),".replace(",", ", ").replace(",  ", ", "),
            f"\t\t\tradius = {fmt(float(radius))},",
            f"\t\t\tlow = {fmt(FLOOR * TILE)},",
            f"\t\t\tmin = vector.create({vec(lo[0], 0, lz[0])}),".replace(",", ", ").replace(",  ", ", "),
            f"\t\t\tmax = vector.create({vec(lo[1], 0, lz[1])}),".replace(",", ", ").replace(",  ", ", "),
            "\t\t},",
        ]
    lines += ["\t},", "}", "", "return Course", ""]
    write_text("Scripts/Course.luau", "\n".join(lines))


def write_materials():
    """The toon material the kit's models are drawn with, and the ground's."""
    colormap = cli("guid", PROJECT, f"{KIT}/Textures/colormap.png").strip()
    write_text("Materials/Course Toon.umat", f"""(
    shader: "builtin:toon",
    properties: {{
        "base_map": Texture("{colormap}"),
        "bands": Float(3.0),
        "softness": Float(0.12),
        "shadow_color": Color((0.62, 0.66, 0.95, 1.0)),
        "ambient_strength": Float(0.9),
        "specular": Float(0.18),
        "glossiness": Float(40.0),
        "rim": Float(0.22),
        "rim_width": Float(0.35),
        "rim_color": Color((1.0, 0.97, 0.88, 1.0)),
        "outline": Float(0.0),
    }},
)
""")
    write_text("Materials/Ball Toon.umat", f"""(
    shader: "builtin:toon",
    properties: {{
        "base_map": Texture("{colormap}"),
        "bands": Float(3.0),
        "softness": Float(0.08),
        "shadow_color": Color((0.7, 0.6, 0.9, 1.0)),
        "specular": Float(0.7),
        "glossiness": Float(90.0),
        "rim": Float(0.45),
        "rim_width": Float(0.4),
        "rim_color": Color((1.0, 1.0, 1.0, 1.0)),
        "outline": Float(0.35),
        "outline_color": Color((0.35, 0.08, 0.1, 1.0)),
    }},
)
""")
    stripes = cli("guid", PROJECT, "Textures/Lawn.png").strip()
    write_text("Materials/Lawn.umat", f"""(
    shader: "builtin:toon",
    tiling: (24.0, 24.0),
    properties: {{
        "base_map": Texture("{stripes}"),
        "base_color": Color((1.0, 1.0, 1.0, 1.0)),
        "bands": Float(2.0),
        "softness": Float(0.2),
        "shadow_color": Color((0.55, 0.7, 0.95, 1.0)),
        "specular": Float(0.0),
        "rim": Float(0.0),
    }},
)
""")


def write_post():
    write_text("Settings/Post Process.upost", POST)


# ---------------------------------------------------------------- the scene

def q(s):
    return shlex.quote(s)


def component(text):
    return "--component " + q(text)


def build_scene():
    lines = []
    add = lines.append

    add("set Cube --delete")
    add("set Ground --delete")
    add("scene --lighting " + q(
        "(sky: Procedural, sky_tint: (r: 0.42, g: 0.62, b: 1.0), ground_color: (r: 0.45, g: 0.62, b: 0.36), "
        "atmosphere: 0.85, sun_size: 0.05, ambient: Sky, ambient_intensity: 0.95, reflection_intensity: 0.6, "
        "fog: true, fog_mode: Exponential, fog_color: (r: 0.78, g: 0.88, b: 1.0), fog_density: 0.006)"))

    # The sun: warm, high in the afternoon, soft shadows with contact shadows under the ball.
    add('set "Directional Light" --name Sun --at 0,20,0 --rotation -52,-148,0 ' + component(
        "Light((kind: Directional, color: (r: 1.0, g: 0.93, b: 0.8), intensity: 1.9, shadows: Soft, "
        "shadow_strength: 0.85, shadow_bias: 0.03, shadow_normal_bias: 0.3, contact_shadows: true, "
        "contact_shadow_length: 0.25))"))

    # The lawn the course stands on.
    add("spawn Lawn --at 20,-0.02,-4 --scale 40,1,40 " + component(
        'MeshRenderer((mesh: "builtin:plane", material: "path:Materials/Lawn.umat", cast_shadows: false))')
        + " " + component("Collider((shape: Box, fit_to_mesh: false, size: (10, 0.02, 10), center: (0, -0.01, 0)))"))

    # ---- The holes.
    for i, hole in enumerate(course.HOLES, 1):
        ox, oz = hole["origin"]
        parent = f"Hole {i}"
        add(f"spawn {q(parent)} --at {vec(ox, 0, oz)}")
        for n, (piece, col, row, turn, level) in enumerate(hole["tiles"]):
            name = f"{piece} {col}-{row}"
            add(f"place {KIT}/{piece}.glb --parent {q(parent)} --name {q(name)} "
                f"--at {vec(col * TILE, level * TILE, row * TILE)} --rotation 0,{turn},0 --scale {vec(TILE, TILE, TILE)}")
            if level > 0:
                # The raised tile's legs.
                add(f"place {KIT}/supports-low.glb --parent {q(parent)} --name {q('legs ' + name)} "
                    f"--at {vec(col * TILE, 0, row * TILE)} --scale {vec(TILE, level / 0.5 * TILE, TILE)}")
            if piece == "windmill":
                windmill(add, parent, name)
        # Its collision: the merged tiles, not drawn.
        add(f"spawn Walls --parent {q(parent)} --tag Course " + component(
            f'MeshRenderer((enabled: false, mesh: "path:Models/Collision/Hole {i} Walls.glb#m0", cast_shadows: false))')
            + " " + component('Collider((shape: Mesh, material: "path:Physics/Course.uphysmat"))'))
        add(f"spawn Floor --parent {q(parent)} --tag Course --layer Floor " + component(
            f'MeshRenderer((enabled: false, mesh: "path:Models/Collision/Hole {i} Floor.glb#m0", cast_shadows: false))')
            + " " + component('Collider((shape: Mesh, material: "path:Physics/Course.uphysmat"))'))
        # The flag in its cup.
        cx, cy, cz = cell_center(hole, hole["cup"])
        color = ["red", "blue", "green", "red"][(i - 1) % 4]
        add(f"place {KIT}/flag-{color}.glb --parent {q(parent)} --name Flag "
            f"--at {vec(cx - ox, cy - 0.06, cz - oz)} --scale {vec(TILE * 1.1, TILE * 1.1, TILE * 1.1)}")

    decorations(add)

    # ---- The ball: the kit's red ball, a little bigger than the kit has it, rolling on
    # physics, with a short white trail.
    tee = cell_center(course.HOLES[0], course.HOLES[0]["tee"])
    add(f"place {KIT}/ball-red.glb --name Ball --tag Ball --layer Ball --at {vec(tee[0], tee[1] + 0.1, tee[2])} --scale 2.4,2.4,2.4 "
        + component("RigidBody((mass: 0.046, linear_damping: 0.05, angular_damping: 0.4, continuous: true, interpolate: true))")
        + " " + component('Collider((shape: Sphere, fit_to_mesh: false, radius: 0.035, material: "path:Physics/Ball.uphysmat"))')
        + " " + component('Scripts((slots: [(script: "path:Scripts/Ball.luau", enabled: true, fields: [])]))'))
    add('set Ball/ball-red ' + component(
        'MeshRenderer((mesh: "path:Models/Minigolf/ball-red.glb#m0", material: "path:Materials/Ball Toon.umat"))'))
    add("spawn Trail --parent Ball " + component(
        "TrailRenderer((time: 0.35, min_vertex_distance: 0.04, width: 0.07, intensity: 1.0, emitting: true, "
        "color: (keys: [(time: 0.0, color: (r: 1.0, g: 1.0, b: 1.0), opacity: 0.55), (time: 1.0, color: (r: 1.0, g: 0.9, b: 0.95), opacity: 0.0)])))"))
    # A soft ring under the ball while it waits for the next shot.
    add("spawn Marker --at 0,0,0 --rotation -90,0,0 " + component(
        "LineRenderer((world_space: false, closed: true, width: 0.035, alignment: TransformZ, "
        "color: (keys: [(time: 0.0, color: (r: 0.48, g: 0.32, b: 0.95), opacity: 0.9), (time: 1.0, color: (r: 0.48, g: 0.32, b: 0.95), opacity: 0.9)])))"))

    # ---- The aim: a line along the ground, and where it bounces after the first wall.
    for name in ("Aim Line", "Aim Bounce"):
        add(f"spawn {q(name)} --rotation -90,0,0 " + component(
            "LineRenderer((world_space: true, width: 0.12, alignment: TransformZ, intensity: 1.0, "
            "color: (keys: [(time: 0.0, color: (r: 0.48, g: 0.32, b: 0.95), opacity: 0.95), (time: 0.7, color: (r: 0.85, g: 0.4, b: 0.9), opacity: 0.8), (time: 1.0, color: (r: 1.0, g: 0.45, b: 0.7), opacity: 0.05)])))"))

    # ---- Effects.
    # Confetti in the palette's colours, one emitter each, under one parent the game moves.
    add("spawn Confetti --rotation 90,0,0")
    palette = [(1.0, 0.36, 0.3), (1.0, 0.78, 0.2), (0.3, 0.85, 0.6), (0.35, 0.65, 1.0), (0.66, 0.48, 1.0), (1.0, 0.5, 0.78)]
    for k, (r, g, b) in enumerate(palette, 1):
        add(f"spawn {q(f'Confetti {k}')} --parent Confetti " + component(
            "ParticleSystem((play_on_start: false, looping: false, rate: 0, max_particles: 300, shape: Cone, angle: 40, radius: 0.15, "
            "lifetime_min: 2.0, lifetime_max: 3.0, speed_min: 2.2, speed_max: 4.4, size_min: 0.15, size_max: 0.26, end_size: 0.9, "
            f"color: (r: {r}, g: {g}, b: {b}), end_color: (r: {r}, g: {g}, b: {b}), opacity: 1, end_opacity: 0.0, intensity: 1.0, "
            "gravity: 0.3, drag: 1.1, spin_min: -400, spin_max: 400, world_space: true, blend: Alpha))"))
    add("spawn Sparkles " + component(
        "ParticleSystem((play_on_start: false, looping: false, rate: 0, max_particles: 200, shape: Sphere, radius: 0.2, "
        "lifetime_min: 0.5, lifetime_max: 1.1, speed_min: 1.5, speed_max: 4, size_min: 0.08, size_max: 0.18, end_size: 0.0, "
        "color: (r: 1.0, g: 0.95, b: 0.6), end_color: (r: 1.0, g: 0.6, b: 0.85), opacity: 1, end_opacity: 0.2, intensity: 3.0, "
        "gravity: -0.1, drag: 2.0, world_space: true, blend: Additive))"))
    add("spawn Puff " + component(
        "ParticleSystem((play_on_start: false, looping: false, rate: 0, max_particles: 120, shape: Hemisphere, radius: 0.05, "
        "lifetime_min: 0.35, lifetime_max: 0.7, speed_min: 0.4, speed_max: 1.4, size_min: 0.08, size_max: 0.16, end_size: 2.2, "
        "color: (r: 1.0, g: 1.0, b: 1.0), end_color: (r: 0.95, g: 0.97, b: 1.0), opacity: 0.8, end_opacity: 0.0, "
        "gravity: -0.05, drag: 3.0, world_space: true, blend: Alpha))"))

    # ---- The camera, the game, the pause menu.
    add('set "Main Camera" --at 0,6,14 --rotation -20,0,0 ' + component(
        "Camera((field_of_view: 50, near: 0.05, far: 400, anti_aliasing: Taa, msaa: Off))")
        + " " + component('Scripts((slots: [(script: "path:Scripts/CameraRig.luau", enabled: true, fields: [])]))'))
    add("spawn Game " + component("AudioSource((play_on_start: false, spatial: false, volume: 1.0))")
        + " " + component(
            'Scripts((slots: [(script: "path:Scripts/Golf.luau", enabled: true, fields: ['
            '(name: "title_font", value: Asset("path:Fonts/LilitaOne-Regular.ttf")), '
            '(name: "body_font", value: Asset("path:Fonts/Sniglet-ExtraBold.ttf")), '
            '(name: "putt_sound", value: Asset("path:Audio/Putt.usynth")), '
            '(name: "bounce_sound", value: Asset("path:Audio/Bounce.usynth")), '
            '(name: "cup_sound", value: Asset("path:Audio/Cup.usynth")), '
            '(name: "fanfare_sound", value: Asset("path:Audio/Fanfare.usynth")), '
            '(name: "click_sound", value: Asset("path:Audio/Click.usynth")), '
            '(name: "splash_sound", value: Asset("path:Audio/Whoosh.usynth")), '
            '(name: "charge_sound", value: Asset("path:Audio/Charge.usynth"))'
            ']), (script: "path:Scripts/PauseMenu.luau", enabled: true, fields: ['
            '(name: "title_font", value: Asset("path:Fonts/LilitaOne-Regular.ttf")), '
            '(name: "body_font", value: Asset("path:Fonts/Sniglet-ExtraBold.ttf")), '
            '(name: "click_sound", value: Asset("path:Audio/Click.usynth"))'
            '])]))'))
    add('spawn "Charge Tone" ' + component(
        'AudioSource((clip: "path:Audio/Charge.usynth", play_on_start: false, looping: true, spatial: false, volume: 0.5, bus: Interface))'))
    add("spawn Ambience " + component(
        'AudioSource((clip: "path:Audio/Birds.usynth", play_on_start: true, looping: true, spatial: false, volume: 0.35, bus: Music))'))
    return lines


def windmill(add, parent, name):
    """The windmill's sails, lowered so they sweep across its door, turning, with a
    collider on each sail (a kinematic body the script turns). The sails are on their own
    layer: the ball bounces off them, but the aim and the camera look past them."""
    sails = f"{parent}/{name}/windmill/blades"
    add(f"set {q(sails)} --at 0,0.69,-0.47 " + component("RigidBody((body_type: Kinematic))")
        + " " + component('Scripts((slots: [(script: "path:Scripts/Sails.luau", enabled: true, fields: [])]))'))
    for k, angle in enumerate((45, 135, 225, 315)):
        add(f"spawn {q('Sail ' + str(k + 1))} --parent {q(sails)} --layer Sails --rotation 0,0,{angle} " + component(
            "Collider((shape: Box, fit_to_mesh: false, center: (0.0, 0.34, 0.0), size: (0.14, 0.52, 0.1)))"))


def decorations(add):
    """The park around the holes: big flags, a castle and a windmill, and the kit's
    standalone gates, all only to look at."""
    deco = [
        ("flag-large-red", -4.5, -3.5, 20), ("flag-large-blue", 4.5, 9.0, -30),
        ("flag-large-green", 5.5, -4.0, 10), ("flag-large-red", 20.0, 10.5, 0),
        ("flag-large-blue", 19.5, -4.5, 45), ("flag-large-green", 32.0, 11.5, -10),
        ("flag-large-red", 32.0, -5.0, 0), ("flag-large-blue", 45.0, 3.0, 25),
        ("structure-windmill", 5.0, 1.0, 30), ("structure-windmill", 46.0, -5.0, -40),
        ("structure-gate-building", 20.0, 3.5, 90), ("structure-gate-wide", 29.0, -5.5, 15),
        ("structure-gates", 14.5, 9.5, -20), ("structure-gate", 33.5, -6.5, 60),
    ]
    add("spawn Park")
    for n, (model, x, z, turn) in enumerate(deco, 1):
        s = 3.0 if model.startswith("structure") else 1.6
        add(f"place {KIT}/{model}.glb --parent Park --name {q(f'{model} {n}')} --at {vec(x, 0, z)} "
            f"--rotation 0,{turn},0 --scale {vec(s, s, s)}")


def import_settings():
    """Every tile drawn with the toon material."""
    used = {t[0] for h in course.HOLES for t in h["tiles"]}
    used |= {"supports-low", "flag-red", "flag-blue", "flag-green", "flag-large-red", "flag-large-blue",
             "flag-large-green", "structure-windmill", "structure-gate-building", "structure-gate-wide",
             "structure-gates", "structure-gate", "ball-red"}
    for piece in sorted(used):
        cli("import", PROJECT, f"{KIT}/{piece}.glb", "--material", "colormap=Materials/Course Toon.umat")
    return used


def main():
    pictures.write_lawn(os.path.join(ASSETS, "Textures", "Lawn.png"))
    write_collision()
    write_physics_layers()
    write_course_module()
    write_post()
    cli("check", PROJECT, "--no-types", check=False)  # .meta files for what's new
    write_materials()
    used = import_settings()
    cli("new-scene", PROJECT, "Scenes/Main.uscene", "--force")
    lines = build_scene()
    batch = os.path.join(PROJECT, "Library", "build-scene.txt")
    os.makedirs(os.path.dirname(batch), exist_ok=True)
    with open(batch, "w", newline="\n", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    cli("batch", PROJECT, "Main", batch)
    print(f"Main.uscene: {len(lines)} changes; kit models used: {len(used)}")


POST = """(
    tonemapping: (enabled: true, mode: Neutral),
    exposure: (enabled: true, mode: Fixed, compensation: -0.15, min_ev: -4.0, max_ev: 4.0, adaptation_speed: 2.0),
    bloom: (enabled: true, intensity: 0.22, threshold: 1.1, scatter: 0.65, tint: (r: 1.0, g: 0.95, b: 0.9)),
    color_adjustments: (
        enabled: true,
        temperature: 0.06,
        tint: 0.0,
        contrast: 0.08,
        saturation: 0.04,
        shadows_tint: (r: 0.92, g: 0.94, b: 1.0),
        highlights_tint: (r: 1.0, g: 0.98, b: 0.94),
    ),
    vignette: (enabled: true, intensity: 0.18, smoothness: 0.5, color: (r: 0.1, g: 0.12, b: 0.3), rounded: false),
    ambient_occlusion: (enabled: true, mode: Cortao, quality: Medium, intensity: 0.8, radius: 0.5, denoise: true),
    sharpening: (enabled: true, sharpness: 0.25),
    custom: [],
    turned_off: [],
)
"""

if __name__ == "__main__":
    main()
