![Void Courier, Tin Can Alley and Putt Party](splash.png)

# Umbara Minigames

Three small games made with [Umbara](https://github.com/umbara-engine/Umbara) 0.1.1, each with
its own theme and look. Every asset is free to use and to publish: models and textures are CC0,
fonts are OFL. Each project's `CREDITS.md` lists every asset, its author, where it came from and
its licence. Each project's `README.md` gives its controls and how to rebuild its scene from
`Source/`.

| Game | Theme | Look | Art |
|---|---|---|---|
| [Void Courier](Void%20Courier) | Arcade space run: dodge debris, collect cells and parcels, chain combos | Synthwave neon on black, with bloom and particles | Kenney Space Kit (CC0) |
| [Tin Can Alley](Tin%20Can%20Alley) | A fair-style can toss, five rounds of throwing baseballs | Realistic: a back garden at dusk, PBR, depth of field | Poly Haven (CC0) |
| [Putt Party](Putt%20Party) | Mini golf, four holes with par and a scorecard | Bright and toon: pastel colours, a sunny sky | Kenney Minigolf Kit (CC0) |

All three have a title screen, a results screen with play again, a best score kept with
`Save`, and a pause menu (Esc / Start) with sound and graphics settings.

## Playing them

Clone this repository and open a game's folder as a project in the Umbara editor (*Open
Project* on the start page), then press Play, or build it with *File → Build Settings*. From
the command line, `umbara-cli build "<game folder>"` builds it as its Build Settings say. Each
folder is a project of its own; `Library/` (caches made on each machine), `Builds/` and
`Screenshots/` aren't in the repository.

Or take a game's package from the
[releases](https://github.com/umbara-engine/Minigames/releases) and import it into a new
project (*Assets → Import Package…*, or a double-click on the `.umbarapkg`): the project
becomes that game, with its scene, settings, layers and Build Settings.

## How they were made

Each scene is built from scratch by the scripts in its `Source/` folder through `umbara-cli`, so
a change to a level is a change to its script, not to the `.uscene` file. They were made to
find what the engine lacked for real games: what they found was fixed in Umbara before 0.1.1.

## Licence

The code (scripts and build scripts) is under the [MIT licence](LICENSE). The art keeps its own
licence (CC0 or OFL), listed in each game's `CREDITS.md`.
