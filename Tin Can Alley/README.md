# Tin Can Alley

A fairground tin-can toss in a sunny back garden, late in the afternoon. Pyramids of rusty
tins stand on a plank across two piles of crates (and, further off, on the picnic table);
you have a handful of baseballs to knock them all down. Five rounds, each harder than the
last, then the final tally: up to three stars, and your best score kept for next time.

Made with Umbara 0.1.0, entirely from the command line.

## Playing

| | Mouse and keyboard | Gamepad |
|---|---|---|
| Aim | Move the mouse (or WASD / arrow keys) | Right stick (or left stick) |
| Wind up | Hold the left button (or Space) | Hold A (or the right trigger) |
| Throw | Let go | Let go |
| Pause, settings | Esc | Start |
| Start, next, play again | Click, Enter or Space | A |

The ball always flies through the point under the reticle; how long you wind up decides how:
a gentle lob when it's short, a flat, fast throw that sends tins flying when it's long. The
ring round the reticle fills with power and turns red near the top. Held at full power the arm
starts to shake, so time the release rather than holding on. A faint arc shows where the throw
starts off.

### The rounds

1. **Warm-Up**: six tins, three balls.
2. **Twin Stacks**: two pyramids side by side (the right one of smaller tins), four balls.
3. **The Long Shot**: two pyramids on the picnic table, eight metres away.
4. **Mixed Tins**: a ten-tin stack of food tins, cleaner tins, tall polish cans and a heavy
   oil tin on top.
5. **Moving Target**: a pyramid on a tray that slides along the shelf.

### Scoring

- Each tin knocked over: 100 (food tin), 120 (cleaner tin), 150 (polish can), 200 (oil tin).
- Knocked clean off its stand: +50.
- A whole stack down: +250.
- A round cleared with balls to spare: +150 for each.

When only one tin is left standing and it starts to fall, time slows down to watch it go. The
stars at the end are measured against what a near-perfect game scores; the best score (and
best stars) are kept with `Save`.

## The project

- `Assets/Scenes/Main.uscene`: the garden, made by `Source/build_scene.py` (don't edit it by
  hand: edit the script and rebuild).
- `Assets/Prefabs/`: the four tins and the baseball (also made by the script).
- `Assets/Scripts/`:
  - `Game.luau`: the flow (title, rounds, tally, results), scoring, slow motion, the camera
    and its depth of field.
  - `Thrower.luau` (on the camera): aiming, winding up, the ballistic throw, the reticle and the arc.
  - `Rounds.luau`: the five rounds' stacks, balls and lenses.
  - `Hud.luau`, `Theme.luau`: the interface and its look (fonts, colours, panels, buttons).
  - `Can.luau`: a tin (down? off? its clanks); `Ball.luau`: thuds on wood and grass;
    `Slider.luau`: the moving tray; `PauseMenu.luau`: the settings over the paused game.
- `Assets/Audio/Synths/`: the throw's whoosh and the garden's breeze and birds, made as
  they play.
- `Assets/Settings/Post Process.upost`: the look (AgX tonemapping, ambient occlusion, bloom, a
  warm grade, vignette, depth of field).

## Rebuilding the scene

```sh
python Source/build_scene.py path/to/umbara-cli      # or set UMBARA_CLI
umbara-cli check .                                   # 0 errors
umbara-cli run . Main --seconds 12 --input "mouse0@1.0;pointer=960,560@3;mouse0@3.4-3.9"
```

The script writes the scene line by line to `Source/scene.batch`, makes the prefabs again,
then makes `Main.uscene` from scratch with `umbara-cli new-scene --force` and `umbara-cli
batch`. Everything placed in the garden, the light (the sun is lined up with the sun in the
HDRI) and the game's entities and their fields are in it.

Third-party assets and their licences: see [CREDITS.md](CREDITS.md).
