# Asset list

Every third-party asset in `assets/` is listed here with its source and
license. Nothing goes into `assets/` without a line in this file.

## Third-party assets in use

None yet.

## Step 7 (village)

The plan was to use Kenney Nature Kit trees and rocks (and the Quaternius
Animated Human in step 7B). At build time (2026-12-26) the folder
`D:\Personal\assets-raw` did not exist and no Kenney or Quaternius files were
found on the machine, so nothing was copied and `assets/` was not created.

Everything in the village is built in code from simple shapes, coloured from
`VillagePalette`:

| Thing | Made by |
| ----- | ------- |
| Terrain, road, red-earth paths | `scripts/world/village_terrain.gd` |
| Houses, cafe, kade | `scripts/world/village_building.gd` |
| Tea bushes, trees, palms, boulders | `scripts/world/village_plants.gd` |
| Railway, level crossing, tunnel mouths | `scripts/world/railway.gd` |
| Trail gate and walls | `scripts/world/trail_gate.gd` |
| Signs | `scripts/world/sign_board.gd` |
| Distant mountains and mist | `scripts/world/distant_scenery.gd` |

## Fonts

Sinhala sign text uses the operating system's font fallback (on Windows,
Nirmala UI, which ships with Windows). No font file is bundled. To be decided
later: bundle a font with Sinhala glyphs (for example Noto Sans Sinhala, SIL
Open Font License) so signs look the same on every machine.

## When adding an asset

Add a row: file path in `assets/`, pack name, author, source URL, license
(with a link to the license text), date copied, and what it is used for.
