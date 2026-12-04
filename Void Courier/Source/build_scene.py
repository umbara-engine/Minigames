"""Rebuilds Void Courier's scene (Assets/Scenes/Main.uscene) and its materials from scratch.

    python Source/build_scene.py [path/to/umbara-cli]

(or set UMBARA_CLI). Run it from anywhere: the project is this file's parent folder.

What it does:
  1. writes the materials (Assets/Materials/*.umat), pointing at the project's shaders;
  2. makes a new Main scene (`umbara-cli new-scene --force`, keeping its GUID) and fills it
     with one `umbara-cli batch`: the lights and sky, the camera with its starfield, nebula,
     speed lines and the far planet, the ship and its effects, the belt's effects, the grid,
     and the Game, Belt and PauseMenu scripts with their fields.

Scripts, synths, shaders, fonts and models are assets of their own; this only wires them up.
"""

import os
import subprocess
import sys
import tempfile

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(PROJECT, "Assets")
CLI = (sys.argv[1] if len(sys.argv) > 1 else None) or os.environ.get("UMBARA_CLI") or "umbara-cli"
SCENE = "Main"


def cli(*args, quiet=True):
    out = subprocess.run([CLI, *args], capture_output=True, text=True)
    if out.returncode != 0:
        sys.stderr.write(out.stdout + out.stderr)
        raise SystemExit(f"umbara-cli {args[0]} failed")
    if not quiet:
        print(out.stdout.strip())
    return out.stdout.strip()


def write(path, text):
    full = os.path.join(ASSETS, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


# ---------------------------------------------------------------- materials


def color(r, g, b, a=1.0):
    return f"Color(({r}, {g}, {b}, {a}))"


STANDARD = "builtin:standard"


def material(name, shader, props, surface="Opaque", double_sided=False):
    lines = ",\n".join(f'        "{k}": {v}' for k, v in props.items())
    write(
        f"Materials/{name}.umat",
        f"""(
    shader: "{shader}",
    surface: {surface},
    cutoff: 0.5,
    double_sided: {str(double_sided).lower()},
    tiling: (1, 1),
    offset: (0, 0),
    properties: {{
{lines},
    }},
)
""",
    )


def make_materials():
    # The shaders need their .meta (GUID) first: any command reading the project makes them.
    subprocess.run([CLI, "check", PROJECT, "--no-types"], capture_output=True)
    rim = cli("guid", PROJECT, "Shaders/NeonRim.ushader")
    grid = cli("guid", PROJECT, "Shaders/NeonGrid.ushader")
    f = lambda x: f"Float({x})"

    # The ship: a dark hull edged in cyan, magenta neon stripes, a glowing canopy.
    material("ShipHull", rim, {
        "base": color(0.11, 0.12, 0.16), "metallic": f(0.55), "smoothness": f(0.7),
        "rim": color(0.15, 0.9, 1.3), "rim_power": f(3.2),
    })
    material("ShipAccent", STANDARD, {
        "base_color": color(0.08, 0.42, 0.55), "metallic": f(0.5), "smoothness": f(0.7),
        "emission": color(0.2, 0.85, 1.0), "emission_intensity": f(0.55),
    })
    material("ShipPipe", STANDARD, {
        "base_color": color(0.06, 0.06, 0.08), "metallic": f(0.85), "smoothness": f(0.55),
        "emission": color(0.25, 0.9, 1.0), "emission_intensity": f(0.35),
    })
    material("ShipGlass", STANDARD, {
        "base_color": color(0.02, 0.05, 0.08), "metallic": f(0.0), "smoothness": f(0.95),
        "emission": color(0.3, 0.95, 1.0), "emission_intensity": f(3.0),
    })
    # The belt: near-black rock with a hot rim (each rock's rim colour set by the Belt).
    material("Asteroid", rim, {
        "base": color(0.055, 0.05, 0.075), "smoothness": f(0.3),
        "rim": color(3.0, 0.3, 2.2), "rim_power": f(2.4),
    })
    material("Wreck", rim, {
        "base": color(0.13, 0.13, 0.15), "metallic": f(0.7), "smoothness": f(0.55),
        "rim": color(3.4, 1.0, 0.2), "rim_power": f(2.6), "bands": f(1.5),
        "band_color": color(3.0, 0.9, 0.15),
    })
    # Pickups: a white-hot cyan core in a halo; a gold parcel.
    material("Cell", STANDARD, {
        "base_color": color(0.4, 1.0, 1.0), "smoothness": f(0.9),
        "emission": color(0.35, 1.0, 1.0), "emission_intensity": f(9.0),
    })
    material("Halo", rim, {
        "base": color(0, 0, 0), "smoothness": f(0.0),
        "rim": color(0.15, 1.3, 1.8), "rim_power": f(1.4),
    }, surface="Additive")
    material("Parcel", STANDARD, {
        "base_color": color(1.0, 0.72, 0.25), "metallic": f(1.0), "smoothness": f(0.65),
        "emission": color(1.0, 0.55, 0.12), "emission_intensity": f(3.0),
    })
    material("Shield", rim, {
        "base": color(0, 0, 0), "smoothness": f(0.0),
        "rim": color(1.0, 0.25, 0.6), "rim_power": f(2.0),
    }, surface="Additive")
    # The hyperlane's grid and the far planet.
    material("Grid", grid, {
        "color": color(0.9, 0.08, 0.85), "cell": f(8.0), "width": f(1.0),
        "fade": f(170.0), "major": f(4.0),
    }, surface="Additive")
    material("Planet", rim, {
        "base": color(0.025, 0.02, 0.05), "smoothness": f(0.2),
        "rim": color(1.1, 0.3, 2.6), "rim_power": f(3.0),
        "bands": f(0.0),
    })


# ---------------------------------------------------------------- the scene


def q(s):
    """Quotes a batch argument as a shell would ('…' as it is)."""
    return "'" + s.replace("'", "'\"'\"'") + "'"


def rgb(r, g, b):
    return f"(r: {r}, g: {g}, b: {b})"


def gradient(*keys):
    ks = ", ".join(f"(time: {t}, color: {rgb(*c)}, opacity: {o})" for t, c, o in keys)
    return f"(keys: [{ks}])"


def particles(**kw):
    def val(v):
        if isinstance(v, bool):
            return "true" if v else "false"
        return str(v)

    return "ParticleSystem((" + ", ".join(f"{k}: {val(v)}" for k, v in kw.items()) + "))"


def scripts(*slots):
    out = []
    for script, fields in slots:
        fs = ", ".join(f'(name: "{n}", value: {v})' for n, v in fields)
        out.append(f'(script: "path:Scripts/{script}.luau", enabled: true, fields: [{fs}])')
    return "Scripts((slots: [" + ", ".join(out) + "]))"


def ent(name):
    return f'Entity(Some("entity:{name}"))'


def asset(path):
    return f'Asset("path:{path}")'


def build_scene():
    L = []
    add = L.append
    add("set Cube --delete")
    add("set Ground --delete")

    # Deep space: a nearly black sky warming to violet at the horizon; cool ambient light.
    add("scene --lighting " + q(
        "(sky: Gradient, gradient_top: (r: 0.003, g: 0.002, b: 0.01), "
        "gradient_horizon: (r: 0.06, g: 0.012, b: 0.09), gradient_bottom: (r: 0.0, g: 0.0, b: 0.004), "
        "ambient: Color, ambient_color: (r: 0.09, g: 0.09, b: 0.15), ambient_intensity: 1.0, "
        "reflection_intensity: 0.5, fog: false)"))
    # A cool key light from behind the camera, a magenta back light from ahead.
    add('set "Directional Light" --name "Key Light" --rotation -38,24,0 --component '
        + q("Light((kind: Directional, color: (r: 0.72, g: 0.84, b: 1.0), intensity: 1.1, shadows: None))"))
    add('spawn "Rim Light" --rotation 12,190,0 --component '
        + q("Light((kind: Directional, color: (r: 1.0, g: 0.22, b: 0.78), intensity: 1.3, shadows: None))"))
    add('set "Post Process Volume" --component '
        + q('Volume((mode: Global, profile: "path:Settings/Void.upost", weight: 1.0))'))

    # ---- The ship (Kenney's Space Kit craft, its parts re-dressed in neon).
    add("spawn Ship --tag Player --component " + q(
        'AudioSource((clip: "path:Audio/Engine.usynth", looping: true, play_on_start: true, volume: 0.32, spatial: false, bus: Effects))'))
    add("spawn Model --parent Ship")
    add("spawn Hull --parent Ship/Model --at 0,-0.1,0.25 --scale 0.1,0.1,0.1")
    craft = "Models/SpaceKit/spaceCraft4.fbx"
    for i, mat in enumerate(["ShipAccent", "ShipPipe", "ShipHull", "ShipGlass"]):
        add(f'spawn "Part {i}" --parent Ship/Model/Hull --component ' + q(
            f'MeshRenderer((mesh: "path:{craft}#m{i}", material: "path:Materials/{mat}.umat", cast_shadows: false))'))
    exhaust = particles(
        play_on_start=True, looping=True, rate=160, max_particles=300, shape="Cone", angle=4, radius=0.06,
        lifetime_min=0.08, lifetime_max=0.14, speed_min=6, speed_max=10, size_min=0.22, size_max=0.3,
        end_size=0.2, color=rgb(0.25, 0.95, 1), end_color=rgb(0.25, 0.2, 1), opacity=1, end_opacity=0,
        intensity=5, world_space=False, blend="Additive")
    for side, x in (("Left", -0.36), ("Right", 0.36)):
        add(f'spawn "Exhaust {side}" --parent Ship/Model --at {x},0.02,0.72 --rotation 0,180,0 --component ' + q(exhaust))
    trail = ("TrailRenderer((time: 0.06, min_vertex_distance: 0.3, width: 0.022, "
             "width_curve: (keys: [(time: 0.0, value: 1.0), (time: 1.0, value: 0.0)], smooth: false), "
             f"color: {gradient((0, (0.4, 1, 1), 0.7), (1, (1, 0.2, 0.8), 0))}, intensity: 1.5, emitting: true))")
    for side, x in (("Left", -0.98), ("Right", 0.98)):
        add(f'spawn "Trail {side}" --parent Ship/Model --at {x},0.2,0.1 --component ' + q(trail))
    add('spawn "Engine Light" --parent Ship --at 0,0.25,1.4 --component '
        + q("Light((kind: Point, color: (r: 0.3, g: 0.95, b: 1.0), intensity: 6, range: 7, shadows: None))"))
    add("spawn Shield --parent Ship --at 0,0.05,0 --scale 2.4,1.7,3.1 --component " + q(
        'MeshRenderer((mesh: "builtin:sphere", material: "path:Materials/Shield.umat", cast_shadows: false, receive_shadows: false))'))

    # ---- The camera: behind the ship; space's backdrop rides with it.
    add('set "Main Camera" --at 0,2.6,8.5 --component ' + q(
        "Camera((field_of_view: 62, near: 0.3, far: 4000, clear_flags: Skybox, anti_aliasing: Smaa, post_processing: true))"))
    stars = dict(
        play_on_start=True, looping=True, duration=1000, rate=0, shape="Box",
        lifetime_min=1000, lifetime_max=1000, speed_min=0, speed_max=0, end_size=1,
        opacity=1, end_opacity=1, world_space=False, blend="Additive")
    add('spawn Starfield --parent "Main Camera" --at 0,0,-1000 --component ' + q(particles(
        **stars, max_particles=4000, bursts="[(time: 0.0, count: 3200)]", box_size="(3400, 2000, 700)",
        size_min=1.0, size_max=3.6, color=rgb(0.75, 0.88, 1), end_color=rgb(0.75, 0.88, 1), intensity=2.5)))
    add('spawn "Starfield Warm" --parent "Main Camera" --at 0,0,-1100 --component ' + q(particles(
        **stars, max_particles=800, bursts="[(time: 0.0, count: 700)]", box_size="(3600, 2100, 600)",
        size_min=1.6, size_max=5.0, color=rgb(1, 0.45, 0.85), end_color=rgb(1, 0.45, 0.85), intensity=3)))
    # A nebula: a few huge, faint, soft clouds low on the horizon.
    add('spawn Nebula --parent "Main Camera" --at 0,-160,-1700 --component ' + q(particles(
        **{**stars, "opacity": 0.09, "end_opacity": 0.09}, max_particles=64, bursts="[(time: 0.0, count: 48)]",
        box_size="(3400, 600, 400)", size_min=380, size_max=900, color=rgb(0.55, 0.12, 0.9),
        end_color=rgb(0.55, 0.12, 0.9), intensity=1.4)))
    add('spawn "Nebula Glow" --parent "Main Camera" --at 0,-260,-1800 --component ' + q(particles(
        **{**stars, "opacity": 0.07, "end_opacity": 0.07}, max_particles=32, bursts="[(time: 0.0, count: 24)]",
        box_size="(3000, 300, 300)", size_min=500, size_max=1100, color=rgb(1.0, 0.15, 0.55),
        end_color=rgb(1.0, 0.15, 0.55), intensity=1.2)))
    add('spawn Planet --parent "Main Camera" --at 1450,40,-2800 --scale 820,820,820 --component ' + q(
        'MeshRenderer((mesh: "builtin:sphere", material: "path:Materials/Planet.umat", cast_shadows: false, receive_shadows: false))'))
    # Speed lines: streaks flying at the camera, more the faster it goes (the Game sets the rate).
    add('spawn "Speed Lines" --parent "Main Camera" --at 0,0,-170 --rotation 0,180,0 --component ' + q(particles(
        play_on_start=True, looping=True, rate=40, max_particles=800, shape="Cone", angle=0, radius=34,
        lifetime_min=0.85, lifetime_max=1.0, speed_min=170, speed_max=210, size_min=0.05, size_max=0.09,
        end_size=1, color=rgb(0.5, 0.85, 1), end_color=rgb(1, 0.45, 1), opacity=0, end_opacity=0.85,
        intensity=2.2, world_space=False, blend="Additive", render="Stretched", stretch=0.07)))

    # ---- The hyperlane's grid, far below (the Game keeps it under the ship).
    add("spawn Grid --at 0,-16,-220 --scale 70,1,70 --component " + q(
        'MeshRenderer((mesh: "builtin:plane", material: "path:Materials/Grid.umat", cast_shadows: false, receive_shadows: false))'))

    # ---- Effects the Belt and the Game throw bursts from.
    add('spawn "Rock Burst" --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=3000, shape="Sphere", radius=0.6,
        lifetime_min=0.3, lifetime_max=0.9, speed_min=8, speed_max=30, size_min=0.08, size_max=0.16,
        end_size=0.3, color=rgb(1, 0.4, 0.9), end_color=rgb(0.6, 0.2, 1), opacity=1, end_opacity=0,
        intensity=6, drag=1.2, world_space=True, blend="Additive", render="Stretched", stretch=0.04)))
    add('spawn "Rock Chunks" --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=800, shape="Sphere", radius=0.8,
        lifetime_min=1.0, lifetime_max=2.2, speed_min=4, speed_max=16, size_min=0.18, size_max=0.55,
        end_size=0.4, color=rgb(0.16, 0.13, 0.22), end_color=rgb(0.16, 0.13, 0.22), opacity=1, end_opacity=1,
        intensity=1, drag=0.5, spin_min=-300, spin_max=300, world_space=True, blend="Alpha", render="Mesh",
        mesh='"builtin:cube"')))
    add('spawn Sparkle --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=1500, shape="Sphere", radius=0.3,
        lifetime_min=0.25, lifetime_max=0.6, speed_min=4, speed_max=13, size_min=0.08, size_max=0.2,
        end_size=0.2, color=rgb(1, 1, 1), end_color=rgb(1, 1, 1), opacity=1, end_opacity=0,
        intensity=7, drag=1.5, world_space=True, blend="Additive", render="Stretched", stretch=0.03)))
    add('spawn "Ship Burst" --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=1500, shape="Sphere", radius=0.5,
        lifetime_min=0.6, lifetime_max=1.8, speed_min=10, speed_max=48, size_min=0.14, size_max=0.34,
        end_size=0.3, color=rgb(1, 0.92, 0.7), end_color=rgb(1, 0.2, 0.65), opacity=1, end_opacity=0,
        intensity=9, drag=0.9, world_space=True, blend="Additive", render="Stretched", stretch=0.05)))
    add('spawn "Ship Flash" --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=32, shape="Sphere", radius=0.5,
        lifetime_min=0.25, lifetime_max=0.55, speed_min=0, speed_max=2, size_min=9, size_max=16,
        end_size=2.2, color=rgb(1, 1, 1), end_color=rgb(1, 0.3, 0.8), opacity=1, end_opacity=0,
        intensity=8, world_space=True, blend="Additive")))
    add('spawn "Ship Chunks" --component ' + q(particles(
        play_on_start=False, looping=False, rate=0, max_particles=400, shape="Sphere", radius=0.5,
        lifetime_min=2.0, lifetime_max=3.5, speed_min=6, speed_max=24, size_min=0.12, size_max=0.45,
        end_size=0.5, color=rgb(0.3, 0.32, 0.4), end_color=rgb(0.3, 0.32, 0.4), opacity=1, end_opacity=1,
        intensity=1, drag=0.3, spin_min=-400, spin_max=400, world_space=True, blend="Alpha", render="Mesh",
        mesh='"builtin:cube"')))

    # ---- The scripts' entities (their references to each other set once all exist).
    add("spawn Belt")
    add("spawn Game --component " + q(
        'AudioSource((clip: "path:Audio/Music.usynth", looping: true, play_on_start: true, volume: 0.55, spatial: false, bus: Music))'))
    add('spawn "Pause Menu"')

    fonts = [
        ("display_font", asset("Fonts/Audiowide-Regular.ttf")),
        ("label_font", asset("Fonts/Rajdhani-Bold.ttf")),
        ("body_font", asset("Fonts/Rajdhani-SemiBold.ttf")),
    ]
    add("set Ship --component " + q(scripts(("Ship", [
        ("model", ent("Ship/Model")),
        ("exhaust_left", ent("Ship/Model/Exhaust Left")),
        ("exhaust_right", ent("Ship/Model/Exhaust Right")),
        ("trail_left", ent("Ship/Model/Trail Left")),
        ("trail_right", ent("Ship/Model/Trail Right")),
        ("engine_light", ent("Ship/Engine Light")),
        ("shield", ent("Ship/Shield")),
        ("dash_sound", asset("Audio/Dash.usynth")),
        ("boost_sound", asset("Audio/Boost.usynth")),
    ]))))
    add('set "Main Camera" --component ' + q(scripts(("CameraRig", [("target", ent("Ship"))]))))
    add("set Belt --component " + q(scripts(("Belt", [
        ("ship", ent("Ship")),
        ("game", ent("Game")),
        ("rock_mesh_a", asset("Models/SpaceKit/meteorFull.fbx#m0")),
        ("rock_mesh_b", asset("Models/SpaceKit/meteorFullRound.fbx#m0")),
        ("dish_mesh", asset("Models/SpaceKit/satelliteDish.fbx#m0")),
        ("dish_mesh_2", asset("Models/SpaceKit/satelliteDish.fbx#m1")),
        ("rock_material", asset("Materials/Asteroid.umat")),
        ("dish_material", asset("Materials/Wreck.umat")),
        ("cell_material", asset("Materials/Cell.umat")),
        ("halo_material", asset("Materials/Halo.umat")),
        ("parcel_material", asset("Materials/Parcel.umat")),
        ("burst", ent("Rock Burst")),
        ("chunks", ent("Rock Chunks")),
        ("sparkle", ent("Sparkle")),
    ]))))
    add("set Game --component " + q(scripts(
        ("Game", [
            ("ship", ent("Ship")),
            ("belt", ent("Belt")),
            ("camera", ent("Main Camera")),
            ("volume", ent("Post Process Volume")),
            ("grid", ent("Grid")),
            ("speed_lines", ent("Main Camera/Speed Lines")),
            ("ship_burst", ent("Ship Burst")),
            ("ship_flash", ent("Ship Flash")),
            ("ship_chunks", ent("Ship Chunks")),
            ("pickup_sound", asset("Audio/Pickup.usynth")),
            ("parcel_sound", asset("Audio/Parcel.usynth")),
            ("hit_sound", asset("Audio/Hit.usynth")),
            ("explosion_sound", asset("Audio/Explosion.usynth")),
            ("near_miss_sound", asset("Audio/NearMiss.usynth")),
            ("launch_sound", asset("Audio/Launch.usynth")),
            ("game_over_sound", asset("Audio/GameOver.usynth")),
            ("blip_sound", asset("Audio/Blip.usynth")),
        ]),
        ("Hud", fonts),
    )))
    add('set "Pause Menu" --component ' + q(scripts(("PauseMenu", [
        ("title_font", asset("Fonts/Audiowide-Regular.ttf")),
        ("label_font", asset("Fonts/Rajdhani-Bold.ttf")),
        ("body_font", asset("Fonts/Rajdhani-SemiBold.ttf")),
        ("click", asset("Audio/Blip.usynth")),
    ]))))

    cli("new-scene", PROJECT, f"Scenes/{SCENE}.uscene", "--force")
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8", newline="\n") as f:
        f.write("\n".join(L) + "\n")
        batch = f.name
    try:
        print(cli("batch", PROJECT, SCENE, batch).splitlines()[-1])
    finally:
        os.unlink(batch)


if __name__ == "__main__":
    make_materials()
    build_scene()
    print("built Assets/Scenes/Main.uscene")
