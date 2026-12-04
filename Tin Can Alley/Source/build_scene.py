#!/usr/bin/env python3
"""Rebuilds Tin Can Alley's scene (Assets/Scenes/Main.uscene) and its prefabs from scratch
with umbara-cli, so the scene is reproducible: edit this file, not the .uscene.

    python Source/build_scene.py [path/to/umbara-cli]

(or set UMBARA_CLI). Run it from anywhere: it finds the project from its own place.

What it makes:
- the prefabs the game spawns: four kinds of tin can and the baseball (Assets/Prefabs/);
- the backyard: the lawn, a board fence, the picnic table and the crates the cans stand on,
  the garden's odds and ends (a gnome, a planter, a watering can, a bucket, an old tyre, a
  stump, shrubs and grass), all Poly Haven models;
- the late-afternoon light: Poly Haven's "Garden Nook" sky as the HDRI, a low warm sun lined
  up with the sun in it, the post-processing volume;
- the camera with the thrower, the game's manager and the pause menu; ambience.
"""
import math
import os
import random
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
SCENE = 'Main'
CLI = (sys.argv[1] if len(sys.argv) > 1 else None) or os.environ.get('UMBARA_CLI') or 'umbara-cli'

lines = []


def q(s):
    """Quotes a batch argument as a shell would ('…' as it is)."""
    s = str(s)
    assert "'" not in s, s
    return "'" + s + "'"


def v3(x, y, z):
    return '%g,%g,%g' % (x, y, z)


def add(*parts):
    lines.append(' '.join(parts))


def spawn(name, at=None, rot=None, scale=None, parent=None, comps=(), tag=None, layer=None, static=None):
    p = ['spawn', q(name)]
    if parent:
        p += ['--parent', q(parent)]
    if at:
        p += ['--at', v3(*at)]
    if rot:
        p += ['--rotation', v3(*rot)]
    if scale:
        p += ['--scale', v3(*scale)]
    for c in comps:
        p += ['--component', q(c)]
    if tag:
        p += ['--tag', q(tag)]
    if layer:
        p += ['--layer', q(layer)]
    if static:
        p += ['--static', q(static)]
    add(*p)


def place(asset, name, at=(0, 0, 0), rot=None, scale=None, parent=None, comps=()):
    p = ['place', q(asset), '--name', q(name), '--at', v3(*at)]
    if parent:
        p += ['--parent', q(parent)]
    if rot:
        p += ['--rotation', v3(*rot)]
    if scale:
        p += ['--scale', v3(*scale)]
    for c in comps:
        p += ['--component', q(c)]
    add(*p)


def set_(name, at=None, rot=None, comps=(), remove=(), tag=None, layer=None, static=None, delete=False):
    p = ['set', q(name)]
    if at:
        p += ['--at', v3(*at)]
    if rot:
        p += ['--rotation', v3(*rot)]
    for c in comps:
        p += ['--component', q(c)]
    for r in remove:
        p += ['--remove', q(r)]
    if tag:
        p += ['--tag', q(tag)]
    if layer:
        p += ['--layer', q(layer)]
    if static:
        p += ['--static', q(static)]
    if delete:
        p += ['--delete']
    add(*p)


def model(mid):
    return 'Models/%s/%s_1k.gltf' % (mid, mid)


def asset(path):
    return 'Asset("path:%s")' % path


def assets(paths):
    return 'List([%s])' % ', '.join(asset(p) for p in paths)


def script(path, fields=()):
    f = ', '.join('(name: "%s", value: %s)' % (k, v) for k, v in fields)
    return 'Scripts((slots: [(script: "path:%s", enabled: true, fields: [%s])]))' % (path, f)


def box(center, size, material=None):
    m = ', material: "path:%s"' % material if material else ''
    return 'Collider((shape: Box, fit_to_mesh: false, center: (%g, %g, %g), size: (%g, %g, %g)%s))' % (center + size + (m,))


def cylinder(center, radius, height, material=None):
    m = ', material: "path:%s"' % material if material else ''
    return 'Collider((shape: Cylinder, fit_to_mesh: false, center: (%g, %g, %g), radius: %g, height: %g%s))' % (center + (radius, height, m))


def run(*args, stdin=None):
    r = subprocess.run([CLI] + list(args), input=stdin, capture_output=True, text=True, encoding='utf-8')
    if r.returncode != 0:
        sys.stderr.write(r.stdout + r.stderr)
        sys.exit('umbara-cli %s failed' % args[0])
    return r.stdout


# ---------------------------------------------------------------------------------------
# Sounds (Kenney's CC0 packs) and the sun.

CLANKS = ['Audio/Kenney/metalPot1.ogg', 'Audio/Kenney/metalPot2.ogg', 'Audio/Kenney/metalPot3.ogg']
WOOD = ['Audio/Kenney/chop.ogg', 'Audio/Kenney/bookPlace1.ogg', 'Audio/Kenney/bookPlace2.ogg']
GRASS = ['Audio/Kenney/dropLeather.ogg', 'Audio/Kenney/cloth1.ogg']

# The sun in the Garden Nook HDRI is at u = 0.60 (36 degrees right of the image's middle), 25.8
# degrees up. Turning the sky by HDRI_ROTATION puts it SUN_AZIMUTH degrees to the right of the
# camera's view (down -Z); the directional light shines from there.
SUN_AZIMUTH = 105.0
SUN_ELEVATION = 25.8
HDRI_ROTATION = 36.0 - SUN_AZIMUTH

# ---------------------------------------------------------------------------------------
# The prefabs: four tins and the ball. Each is placed, made a prefab, and taken out again.

CANS = {
    # name: (model, radius, height, mass, pitch, points)
    'Tin Can': ('can_rusted', 0.0625, 0.151, 0.16, 1.0, 100),
    'Cleaner Tin': ('cleaner_tin_01', 0.044, 0.130, 0.11, 1.25, 120),
    'Polish Can': ('leather_cleaner_can', 0.035, 0.170, 0.09, 1.4, 150),
}


def make_prefab(name, path):
    add('prefab', q(name), '--path', q(path))
    set_(name, delete=True)


for name, (mid, r, h, mass, pitch, points) in CANS.items():
    place(model(mid), name, comps=[
        'RigidBody((mass: %g, angular_damping: 0.25, linear_damping: 0.02, interpolate: true))' % mass,
        cylinder((0, h / 2, 0), r, h, 'Physics/Can.uphysmat'),
        'AudioSource((play_on_start: false, spatial: true, min_distance: 5, max_distance: 45, volume: 1))',
        script('Scripts/Can.luau', [('clanks', assets(CLANKS)), ('pitch', 'Number(%g)' % pitch), ('points', 'Number(%d)' % points)]),
    ])
    set_(name, tag='Can')
    make_prefab(name, 'Prefabs/%s.uprefab' % name)

# The oil tin: square-ish, tall and heavy, a box.
place(model('oil_tin'), 'Oil Tin', comps=[
    'RigidBody((mass: 0.45, angular_damping: 0.25, linear_damping: 0.02, interpolate: true))',
    box((-0.009, 0.1, -0.001), (0.112, 0.2, 0.15), 'Physics/Can.uphysmat'),
    'AudioSource((play_on_start: false, spatial: true, min_distance: 5, max_distance: 45, volume: 1))',
    script('Scripts/Can.luau', [('clanks', assets(CLANKS)), ('pitch', 'Number(0.75)'), ('points', 'Number(200)')]),
])
set_('Oil Tin', tag='Can')
make_prefab('Oil Tin', 'Prefabs/Oil Tin.uprefab')

place(model('baseball_01'), 'Baseball', comps=[
    'RigidBody((mass: 0.3, angular_damping: 0.4, linear_damping: 0.03, continuous: true, interpolate: true))',
    'Collider((shape: Sphere, fit_to_mesh: false, radius: 0.0375, material: "path:Physics/Ball.uphysmat"))',
    'AudioSource((play_on_start: false, spatial: true, min_distance: 4, max_distance: 40, volume: 1))',
    'TrailRenderer((time: 0.18, min_vertex_distance: 0.05, width: 0.035, color: (keys: [(time: 0.0, color: (r: 1.0, g: 0.97, b: 0.9), opacity: 0.22), (time: 1.0, color: (r: 1.0, g: 0.97, b: 0.9), opacity: 0.0)])))',
    script('Scripts/Ball.luau', [('wood_hits', assets(WOOD)), ('grass_hits', assets(GRASS))]),
])
make_prefab('Baseball', 'Prefabs/Baseball.uprefab')

# ---------------------------------------------------------------------------------------
# The backyard.

set_('Cube', delete=True)
# The lawn: 80 m of leafy grass.
set_('Ground', at=(0, 0, -10), comps=[
    'MeshRenderer((mesh: "builtin:plane", material: "path:Materials/Grass.umat", cast_shadows: false))',
    box((0, -0.05, 0), (10, 0.1, 10), 'Physics/Lawn.uphysmat'),
], tag='Lawn', static='Batching')
add('set', q('Ground'), '--scale', '8,1,8')

# The shelf, fairground style: a plank across two piles of two crates each, the near stacks'
# stand. Its top is SHELF_Y.
SHELF_Z = -3.5
CRATE_H = 0.342
SHELF_Y = 2 * CRATE_H + 0.05
spawn('Shelf')
for side, x, turn in (('Left', -0.66, (2, -3)), ('Right', 0.66, (-2, 4))):
    for level in range(2):
        place(model('wooden_crate_01'), 'Crate %s %d' % (side, level + 1), parent='Shelf',
              at=(x + (0.015 if level else 0), level * CRATE_H, SHELF_Z + (0.02 if level else 0)), rot=(0, 90 + turn[level], 0), comps=[
                  box((0, 0.17, 0.009), (0.825, 0.343, 0.408), 'Physics/Wood.uphysmat'),
              ])
spawn('Plank', parent='Shelf', at=(0, SHELF_Y - 0.025, SHELF_Z), scale=(2.05, 0.05, 0.34), comps=[
    'MeshRenderer((mesh: "builtin:cube", material: "path:Materials/Shelf.umat"))',
    box((0, 0, 0), (1, 1, 1), 'Physics/Wood.uphysmat'),
])

# The picnic table at the back, its long side to the thrower: the long shots' stand. Its top
# (0.746 m) is a box; its benches and legs are boxes too.
TABLE_X, TABLE_Z = 0.7, -7.6
TABLE_Y = 0.746
place(model('wooden_picnic_table'), 'Picnic Table', at=(TABLE_X, 0, TABLE_Z), rot=(0, 96, 0), comps=[
    box((-0.005, 0.722, -0.004), (1.246, 0.048, 2.922), 'Physics/Wood.uphysmat'),
])
spawn('Bench Front', parent='Picnic Table', comps=[box((0.8, 0.43, 0), (0.32, 0.05, 2.9), 'Physics/Wood.uphysmat')])
spawn('Bench Back', parent='Picnic Table', comps=[box((-0.8, 0.43, 0), (0.32, 0.05, 2.9), 'Physics/Wood.uphysmat')])
spawn('Legs', parent='Picnic Table', comps=[box((0, 0.35, 0), (0.25, 0.7, 2.4), 'Physics/Wood.uphysmat')])

# Where stacks go: an empty entity at the middle of each stand's top.
spawn('Spots')
spawn('Shelf Spot', parent='Spots', at=(0, SHELF_Y, SHELF_Z))
# Along the table's top: its right runs down the table's length.
spawn('Table Spot', parent='Spots', at=(TABLE_X, TABLE_Y, TABLE_Z), rot=(0, 6, 0))

# The sliding tray (the last round's): a board on the shelf that a script slides side to side.
TRAY_H = 0.03
spawn('Tray', at=(0, SHELF_Y + TRAY_H / 2 + 0.002, SHELF_Z), scale=(0.56, TRAY_H, 0.3), comps=[
    'MeshRenderer((mesh: "builtin:cube", material: "path:Materials/FencePlanks.umat"))',
    'RigidBody((body_type: Kinematic, interpolate: true))',
    box((0, 0, 0), (1, 1, 1), 'Physics/Wood.uphysmat'),
    script('Scripts/Slider.luau', [('travel', 'Number(0.62)'), ('period', 'Number(3.6)')]),
])
spawn('Tray Spot', parent='Tray', at=(0, 0.5, 0))

# A board fence across the back of the garden, the HDRI's trees and sky above it.
FENCE_Z = -11.0
for i, x in enumerate((-15, -5, 5, 15)):
    spawn('Fence %d' % (i + 1), at=(x, 0.9, FENCE_Z), scale=(10, 1.8, 0.06), comps=[
        'MeshRenderer((mesh: "builtin:cube", material: "path:Materials/FencePlanks.umat"))',
        box((0, 0, 0), (1, 1, 1), 'Physics/Wood.uphysmat'),
    ], static='Batching')
    spawn('Fence Rail %d' % (i + 1), at=(x, 1.55, FENCE_Z + 0.06), scale=(10, 0.09, 0.05), comps=[
        'MeshRenderer((mesh: "builtin:cube", material: "path:Materials/FencePlanks.umat"))',
    ], static='Batching')
    spawn('Fence Rail Low %d' % (i + 1), at=(x, 0.3, FENCE_Z + 0.06), scale=(10, 0.09, 0.05), comps=[
        'MeshRenderer((mesh: "builtin:cube", material: "path:Materials/FencePlanks.umat"))',
    ], static='Batching')

# The garden's odds and ends.
spawn('Garden')
place(model('garden_gnome'), 'Gnome', parent='Garden', at=(2.05, 0, -3.5), rot=(0, 28, 0), comps=[
    box((-0.015, 0.3, 0.007), (0.24, 0.6, 0.2), 'Physics/Wood.uphysmat')])
place(model('planter_box_01'), 'Planter', parent='Garden', at=(-2.9, 0, -4.6), rot=(0, 78, 0), comps=[
    box((0, 0.213, 0), (0.913, 0.425, 0.414), 'Physics/Wood.uphysmat')])
place(model('shrub_03'), 'Planter Flowers', parent='Garden', at=(-2.9, 0.38, -4.6), rot=(0, 78, 0), scale=(1.1, 1.1, 1.1))
place(model('watering_can_metal_01'), 'Watering Can', parent='Garden', at=(-2.35, 0, -3.3), rot=(0, 130, 0), comps=[
    box((0, 0.097, 0.051), (0.19, 0.197, 0.45), 'Physics/Wood.uphysmat')])
place(model('wooden_bucket_01'), 'Bucket', parent='Garden', at=(2.7, 0, -6.3), rot=(0, -20, 0), comps=[
    cylinder((0, 0.175, 0), 0.172, 0.349, 'Physics/Wood.uphysmat')])
place(model('old_tyre'), 'Old Tyre', parent='Garden', at=(-3.4, 0.082, -7.4), rot=(90, 0, 18), comps=[
    cylinder((0, 0, 0), 0.3, 0.165, 'Physics/Lawn.uphysmat')])
place(model('tree_stump_01'), 'Stump', parent='Garden', at=(3.9, 0.17, -8.6), rot=(0, 40, 0))
place(model('wooden_crate_01'), 'Spare Crate', parent='Garden', at=(-2.2, 0, -9.3), rot=(0, 15, 0))

# Shrubs along the fence.
SHRUB = model('shrub_02')
for i, (x, z, ry, s) in enumerate([(-7.5, -10.6, 10, 1.3), (-4.6, -10.8, 80, 1.1), (4.8, -10.7, 200, 1.25),
                                    (8.2, -10.5, 140, 1.35), (0.3, -10.9, 300, 0.9)]):
    place(SHRUB, 'Shrub %d' % (i + 1), parent='Garden', at=(x, 0, z), rot=(0, ry, 0), scale=(s, s, s))

# Tufts of grass over the lawn (the same every time: a seeded scatter).
rnd = random.Random(7)
TUFT = model('grass_medium_02')
spawn('Tufts', parent='Garden')
n = 0
while n < 46:
    x = rnd.uniform(-6, 6)
    z = rnd.uniform(-10.5, -1.2)
    # Not where the cans or balls would be confusing: in front of and around the stands.
    if abs(x) < 2.0 and -8.6 < z < -1.5:
        continue
    s = rnd.uniform(0.9, 1.5)
    place(TUFT, 'Tuft %d' % n, parent='Garden/Tufts', at=(x, 0, z), rot=(0, rnd.uniform(0, 360), 0), scale=(s, s, s))
    n += 1

# ---------------------------------------------------------------------------------------
# Light: the sky, the sun lined up with it, the post-processing volume.

add('scene', '--lighting', q('(sky: Hdri, hdri: "path:Skies/garden_nook_1k.hdr", hdri_rotation: %g, hdri_exposure: 0.0, ambient: Sky, ambient_intensity: 1.0, reflection_intensity: 1.0, fog: false)' % HDRI_ROTATION))
set_('Directional Light', at=(0, 6, 0), rot=(-SUN_ELEVATION, 180 - SUN_AZIMUTH, 0), comps=[
    'Light((kind: Directional, color: (r: 1.0, g: 0.83, b: 0.62), intensity: 2.6, shadows: Pcss, light_size: 1.2, shadow_strength: 1.0, shadow_bias: 0.03, shadow_normal_bias: 0.3, contact_shadows: true, contact_shadow_length: 0.25))',
])
add('set', q('Directional Light'), '--name', q('Sun'))

# ---------------------------------------------------------------------------------------
# The camera (the thrower's eyes) and the game.

def entity(name):
    return 'Entity(Some("entity:%s"))' % name


def sound(path):
    return asset('Audio/' + path)


# The aiming arc: a faint ribbon through the first part of the throw, fading out.
spawn('Aim Arc', comps=[
    'LineRenderer((world_space: true, width: 0.011, cast_shadows: false, '
    'width_curve: (keys: [(time: 0.0, value: 1.0), (time: 1.0, value: 0.7)], smooth: false), '
    'color: (keys: [(time: 0.0, color: (r: 1.0, g: 0.96, b: 0.88), opacity: 0.0), (time: 0.3, color: (r: 1.0, g: 0.96, b: 0.88), opacity: 0.38), '
    '(time: 1.0, color: (r: 1.0, g: 0.96, b: 0.88), opacity: 0.0)])))',
])

set_('Main Camera', at=(0, 1.36, 0.45), rot=(-8, 0, 0), comps=[
    'Camera((field_of_view: 34, near: 0.05, far: 300, anti_aliasing: Taa))',
    script('Scripts/Thrower.luau', [
        ('ball', asset('Prefabs/Baseball.uprefab')),
        ('whoosh', sound('Synths/Whoosh.usynth')),
        ('arc', entity('Aim Arc')),
    ]),
])

# The game: rounds, score, the camera's moves, the results.
spawn('Game', comps=[script('Scripts/Game.luau', [
    ('tin', asset('Prefabs/Tin Can.uprefab')),
    ('cleaner', asset('Prefabs/Cleaner Tin.uprefab')),
    ('polish', asset('Prefabs/Polish Can.uprefab')),
    ('oil', asset('Prefabs/Oil Tin.uprefab')),
    ('volume', entity('Post Process Volume')),
    ('tray', entity('Tray')),
    ('sfx_stack', sound('Kenney/confirmation_002.ogg')),
    ('sfx_round', sound('Kenney/maximize_006.ogg')),
    ('sfx_star', sound('Kenney/pluck_002.ogg')),
    ('sfx_best', sound('Kenney/confirmation_004.ogg')),
    ('sfx_start', sound('Kenney/select_003.ogg')),
    ('sfx_miss', sound('Kenney/drop_002.ogg')),
    ('sfx_tick', sound('Kenney/tick_002.ogg')),
])])
spawn('Pause Menu', comps=[script('Scripts/PauseMenu.luau')])

# The garden's sound: a breeze and birds, everywhere (not spatial), soft.
spawn('Ambience', comps=[
    'AudioSource((clip: "path:Audio/Synths/Garden.usynth", play_on_start: true, looping: true, spatial: false, volume: 0.55))',
])

open(os.path.join(HERE, 'scene.batch'), 'w', encoding='utf-8', newline='\n').write(
    '# Made by Source/build_scene.py: the scene, line by line (umbara-cli batch).\n' + '\n'.join(lines) + '\n')

# Prefabs are made again each time: their files go first (their .meta, their GUIDs, stay).
for name in list(CANS) + ['Oil Tin', 'Baseball']:
    f = os.path.join(PROJECT, 'Assets', 'Prefabs', name + '.uprefab')
    if os.path.exists(f):
        os.remove(f)

run('new-scene', PROJECT, 'Scenes/%s.uscene' % SCENE, '--force')
print(run('batch', PROJECT, SCENE, os.path.join(HERE, 'scene.batch')).strip().splitlines()[-1])
