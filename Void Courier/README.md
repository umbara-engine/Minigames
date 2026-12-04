# Void Courier

A neon space arcade game made with Umbara. You fly a courier ship down an endless debris
belt at night: dodge the rocks and the wrecked satellite dishes, pick up energy cells and
the odd golden parcel, and see how far you get before your shield gives out.

## How to play

- The ship flies forward on its own and keeps getting faster; the belt gets denser.
- **Energy cells** (cyan) score points and refill your boost. Grab them in a row to build
  the **multiplier** (up to x8); it drops if you go a few seconds without one, or get hit.
- **Parcels** (gold cubes) are worth a lot and give back one shield pip.
- **Close calls**: skimming past a rock scores a bonus (more while dashing).
- **Boost** to go faster and score double distance points while it lasts.
- **Dash** is a quick sideways barrel roll that makes you untouchable for a moment, with a
  short cooldown.
- You have three shield pips. Each hit takes one; the next hit with none left ends the run.
  Your best score is saved.

Walls of rocks with a single gap, and curving or spiral chains of cells, show up as the
run goes on.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | WASD / arrow keys | left stick / d-pad |
| Boost | Space | A / right trigger |
| Dash | Shift | X / LB / RB |
| Launch, play again | Space / Enter | A |
| Pause and settings | Esc | Start |

The pause menu has volume, music, screen shake and display settings; they are saved.

## Project layout

- `Assets/Scenes/Main.uscene`: the only scene (title, run and results all happen in it).
- `Assets/Scripts/`: `Game` (states, scoring, difficulty, effects), `Ship` (flight, boost,
  dash, exhaust and shield effects), `Belt` (spawning, pooling and collisions of rocks,
  wrecks, cells and parcels), `CameraRig`, `Hud` (title, run and results UI) and
  `PauseMenu`.
- `Assets/Audio/`: every sound and the music, as synths.
- `Assets/Shaders/`: `NeonRim` (rim-lit hulls and rocks, hit flashes) and `NeonGrid` (the
  floor grid).

## Rebuilding the scene

The scene and the materials are generated; edit `Source/build_scene.py`, not the
`.uscene`, then run:

```
python Source/build_scene.py path/to/umbara-cli
```

(or set `UMBARA_CLI` and leave the argument out). It recreates `Assets/Materials/*.umat`
and `Assets/Scenes/Main.uscene` from scratch. Then check and play it:

```
umbara-cli check .
umbara-cli run . Main --seconds 30 --input "space@1"
```

For testing, F9 during a run toggles a simple autopilot that steers for cells and around
rocks.

## Credits

See [CREDITS.md](CREDITS.md).
