# Asset list

Every third-party asset in `assets/` is listed here with its source and
license. Nothing goes into `assets/` without a line in this file.

## Third-party assets in use

| File | Pack | Author | Source | License | Copied | Used for |
| ---- | ---- | ------ | ------ | ------- | ------ | -------- |
| `assets/characters/animated_human/animated_human.fbx` (from `FBX/Animated Human.fbx`) | Animated Human | Quaternius | https://quaternius.com | CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/ (text in `License.txt` next to it) | 2026-12-26 | The player character (step 7B) |
| `assets/characters/animated_human/ClothedDarkSkin.png` (from `Blend/Textures/`) | Animated Human | Quaternius | as above | CC0 1.0 | 2026-12-26 | Source palette of the character (not used by the game) |
| `assets/characters/animated_human/villager_palette.png` | derived from `ClothedDarkSkin.png` | this project | n/a | CC0 1.0 (derived) | 2026-12-26 | The character's clothes: same 32x32 layout and skin, off-white shirt (#F1EFE8), dark trousers (#2B2F3A), darker hair (#33261A) |

`villager_material.tres` (same folder) is the material that uses the derived
palette. Only the FBX, the one texture set (dark skin, clothed) and the licence
were copied from the pack.

## Step 7 (village)

The village itself uses no third-party files: the Kenney Nature Kit was never
found on the machine, so trees and rocks are built in code. Only the character
(step 7B) is a third-party asset, listed above.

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
