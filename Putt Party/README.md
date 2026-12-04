# Putt Party

A sunny little mini golf game made with Umbara: four holes built from Kenney's Minigolf Kit,
a bright toon look, and a scorecard at the end.

- **Warm-Up Lane** (par 2): a straight lane over a bump.
- **Windmill Way** (par 3): round the corner and through the windmill, whose sails sweep
  across its door and knock the ball back.
- **Castle Hill** (par 3): up a ramp, through the castle gate, down the other side and round
  a block to the cup.
- **Diamond Green** (par 3): a wide green with a diamond in front of the cup.

Each hole opens with its banner and a look over it; the camera then follows the ball. Holing
out pops the verdict (hole in one, eagle, birdie, par, bogey...) with confetti, sparkles and a
fanfare that grows with how well you did. A ball that leaves the course costs a stroke and goes
back where it was; after 10 strokes it's picked up. The scorecard after the fourth hole shows
every hole against its par, and your best round is saved.

## Controls

| | Mouse and keyboard | Gamepad |
| --- | --- | --- |
| Start, skip, play again | Click, Space or Enter | A |
| Aim | Point at where to putt, or A/D and the arrow keys (Shift: finer) | Left stick |
| Putt | Hold the left button or Space: the meter swings; let go to putt | Hold A, let go |
| Cancel a putt | Right-click or Esc while holding | B |
| Look around | Right-drag, Q/E, mouse wheel to zoom | Right stick, triggers to zoom |
| Overview of the hole | Hold Tab | Hold Y |
| Pause and settings | Esc | Start |

The line on the ground shows where the putt will go (longer the harder) and how it glances
off the first wall in its way.

## Playing it

Open the project in the Umbara editor and play `Assets/Scenes/Main.uscene`, or from the
command line:

```sh
umbara-cli run . Main
```

## Rebuilding the scene

The scene isn't edited by hand: `Source/build.py` makes it again from scratch with
`umbara-cli` (Python 3, nothing to install):

```sh
python Source/build.py path/to/umbara-cli
```

(or put `umbara-cli` on the PATH, or set `UMBARA_CLI`). It writes the collision meshes of each
hole, `Assets/Scripts/Course.luau` (the course's data for the scripts), the materials, the
post-processing and the lawn's texture, sets the kit's models to the toon material, and makes
`Assets/Scenes/Main.uscene` anew. The holes themselves are laid out in `Source/course.py`
(which tile goes where, the tee, the cup and the par); `Source/glb.py` reads and writes the
models' meshes and `Source/pictures.py` paints the lawn.

## How it works

- `Golf.luau` runs the game: title, hole banners, aiming and the power meter, strokes and
  scores, out of bounds, the celebration, the scorecard and the HUD.
- `Ball.luau` holds the ball on the course. The ball bounces off walls, sails and obstacles
  with physics, but rolls over the floors under the script's control: it finds the floor
  below it, keeps it on top and leaves gravity only its pull along the slope, so the ball runs
  smoothly over the seams between tiles and climbs and rolls down the ramps. Over the cup
  there's no floor, so it drops in.
- `CameraRig.luau` follows the ball or looks over a hole, easing between the two.
- `Sails.luau` turns the windmill's sails; `PauseMenu.luau` is the pause and settings menu.
- The sounds (`Assets/Audio/*.usynth`) are synthesized by the engine: the putt, the knocks,
  the cup's rattle, the fanfare, the meter's rising tone, the clicks and the birds.

Credits for the art and fonts are in [CREDITS.md](CREDITS.md).
