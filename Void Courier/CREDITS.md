# Credits

## Third-party assets

| Asset | Files | Author | Source | Licence |
|---|---|---|---|---|
| Space Kit 1.0 (models `spaceCraft4`, `meteorFull`, `meteorFullRound`, `satelliteDish`) | `Assets/Models/SpaceKit/` | Kenney (www.kenney.nl) | https://opengameart.org/sites/default/files/space-kit-1.0.zip | CC0 1.0 (public domain), see `Assets/Models/SpaceKit/License.txt` |
| Audiowide (title, numbers, buttons) | `Assets/Fonts/Audiowide-Regular.ttf` | Brian J. Bonislawsky, Astigmatic (AOETI) | https://github.com/google/fonts/tree/main/ofl/audiowide | SIL Open Font License 1.1, see `Assets/Fonts/Audiowide-OFL.txt` |
| Rajdhani SemiBold and Bold (labels, body text) | `Assets/Fonts/Rajdhani-SemiBold.ttf`, `Assets/Fonts/Rajdhani-Bold.ttf` | Indian Type Foundry | https://github.com/google/fonts/tree/main/ofl/rajdhani | SIL Open Font License 1.1, see `Assets/Fonts/Rajdhani-OFL.txt` |

Only the four Space Kit models the game uses are included, not the whole pack.

## Made for this game

Everything else was made for Void Courier: the scripts (`Assets/Scripts/`), the
sound effects and the music (procedural synths in `Assets/Audio/*.usynth`), the shaders
(`Assets/Shaders/NeonRim.ushader`, `Assets/Shaders/NeonGrid.ushader`), the materials,
the post-processing profile and the scene build script (`Source/build_scene.py`).
`Assets/Scripts/PauseMenu.luau` is adapted from the HighEndRacing sample's pause menu,
restyled and pointed at this game's own fonts and sounds.
