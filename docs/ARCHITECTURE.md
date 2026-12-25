# TRAIL LIFE architecture (v0.1)

CLAUDE.md is the source of truth for rules; this file explains the shape.
Godot 4.7.2, typed GDScript, Compatibility renderer, 1280x720 canvas_items.

## Folders

| Folder        | Contents                                               |
| ------------- | ------------------------------------------------------ |
| `scenes/`     | `.tscn` files: `main/`, `ui/`, later `player/`, `world/`, `jobs/`, `shops/` |
| `scripts/`    | `systems/` (Autoload managers), `ui/`, `player/`, `world/`, ... |
| `resources/`  | `.tres` data: `items/`, `jobs/`, `trails/`, `missions/` |
| `assets/`     | Third-party models, textures, audio (licenses in `docs/ASSET_LIST.md`) |
| `tests/`      | Plain GDScript tests and the runner scene              |

A folder is created only in the step that first puts a file in it.

## Scene flow

```
main_menu.tscn --New Game--> game_world.tscn (+ pause_menu.tscn instance)
      ^                              |
      +-------- Main Menu -----------+   (tree unpaused before the change)
```

- The pause menu is a `CanvasLayer` with `process_mode = ALWAYS`. Esc
  (`pause` action) toggles `get_tree().paused`.
- From step 3, Continue loads the save and then the world.

## Managers (Autoloads)

One responsibility each. A manager is added in the step that needs it,
never as an empty stub. Planned for v0.1:

| Manager          | Step | Owns                                             |
| ---------------- | ---- | ------------------------------------------------ |
| EconomyManager   | 2    | Integer balance, transaction history             |
| SaveManager      | 3    | Versioned JSON, backup, validation, registry     |
| PlayerState      | 4    | Saved position and facing; read by the player on spawn |
| JobManager       | 5    | Job runs, unique shift ids, rewards              |
| InventoryManager | 6    | Items, quantities, weight, capacity, equipment   |
| SurvivalManager  | 8    | Health, energy, hunger, hydration (0 to 100)     |
| TimeManager      | 9    | Game clock, day/night, sleeping                  |
| QuestManager     | 9    | "First Adventure" objectives                     |

Rules:
- Money changes only through `EconomyManager` (earn/spend). Other code
  asks `can_afford()` and calls `spend()`; it never writes the balance.
- Managers do not reach into scenes. Scenes and UI call manager methods
  and listen to manager signals.
- UI scripts only display state and forward clicks. No game rules in UI.
- Managers may call each other only in one direction (e.g. JobManager
  calls EconomyManager). Avoid cycles; use signals for the reverse.

## Signals

Past tense, typed arguments, emitted by the owning manager after the
state change succeeds. Expected examples:

```gdscript
signal money_changed(new_balance: int)          # EconomyManager
signal item_added(item_id: StringName, quantity: int)  # InventoryManager
signal stat_changed(stat: StringName, value: float)    # SurvivalManager
signal job_completed(job_id: StringName, reward: int)  # JobManager
signal objective_completed(objective_id: StringName)   # QuestManager
```

Failed actions (not enough money, no space) return `false` or an error
value to the caller and emit nothing, so the UI can show a clear message.

## Resources (data, not code)

Content lives in custom `Resource` classes saved as `.tres`, so adding a
job or item does not need new logic.

| Resource      | Key fields                                              |
| ------------- | ------------------------------------------------------- |
| `ItemData`    | id, name, price, weight, category, equippable, effect values |
| `JobData`     | id, name, full reward, minimum reward ratio, order count |
| `TrailData`   | id, name, difficulty, checkpoint/discovery ids          |
| `CampingData` | rental price (500), duration, energy after sleep (70 rented / 100 owned) |

Saves store ids (`"water_bottle"`), never Resource paths or objects.

## Player and camera (step 4)

- `PlayerState` exists so Continue can restore the pose before the world
  scene (and the player node) exists. The player writes its pose into it every
  physics tick and reads it in `_ready()`. Saved shape:
  `{"has_pose": false}` or `{"has_pose": true, "x", "y", "z", "yaw"}`.
  Non-numbers, NaN, infinity and absurd values (over 1,000,000) reject the
  section, so the backup is tried. New Game and saves without a `player`
  section call `reset()`, and the player uses the `spawn_point` group node.
- A saved pose outside the map, or a fall below it, returns the player to the
  spawn point (`PlayerMovement.needs_respawn`).
- `player.tscn` holds the body (`player_movement.gd`), the `Interaction` node
  (`player_interaction.gd`) and a top-level `CameraRig` (`camera_rig.gd`,
  SpringArm3D that excludes the player's body).
- Physics layers: 1 world, 2 player, 3 interactable. A solid interactable
  uses layers 1 and 3.
- Physics interpolation is on. The camera follows the body's interpolated
  transform in `_process`, so walking and sprinting do not jitter.
- Movement is relative to the camera yaw. The interaction box (ShapeCast3D)
  also follows the camera yaw, picks the nearest `Interactable`, and ignores
  any whose line of sight is blocked by layer-1 geometry. The prompt reaches
  the HUD through `prompt_changed`, wired in `game_world.gd`.
- Mouse: captured when the world loads and on Resume; visible in menus, in the
  pause menu, and after leaving the world. Losing window focus opens the pause
  menu (only in the world, only if not already paused).

## Save flow (step 3)

Files: `user://save.json` (main), `user://save.backup.json`, and
`user://save.tmp` while writing. Tests point SaveManager at `user://tests/`.

1. A stateful manager registers in `_ready()`:
   `SaveManager.register(&"economy", self)`. It must have
   `to_dict()`, `validate_dict(data) -> bool` (no side effects),
   `from_dict(data) -> bool` and `reset()` (its New Game defaults).
   `validate_dict` and `from_dict` share one parser so they cannot disagree.
2. File format: `{ "version": 1, "managers": { key: dict } }`.
3. Save: write `save.tmp`, read it back and validate it. If the current
   main save is valid, rename it to the backup (a damaged main save never
   replaces a good backup). Then rename `save.tmp` to `save.json`. If that
   last rename fails, the old main save is copied back from the backup.
   Windows may refuse to rename onto an existing file, so the replace helper
   removes the target and retries.
4. Load is all or nothing: parse, check the version (whole number, 1 up to
   the current version, 1 MB size cap), then validate every present section
   before any manager changes. A section missing from an older save gives
   that manager `reset()`. Unknown sections are ignored.
5. If the main file fails, the backup is tried the same way. If both fail,
   the player gets a clear message and no manager changes.
6. New Game calls `reset_all()` and never deletes a save file. The old save
   is replaced only when the player saves again. The menu asks first if the
   main save or the backup exists.
7. Triggers: Save in the pause menu. The autosave after sleeping comes with
   TimeManager (step 9). Saves never contain executable content.

Results are `{ok, message}` dictionaries so UI shows the text as it is.

## Tests

- Run: `<godot> --headless --path . res://tests/test_runner.tscn`
  (a scene, so Autoloads load). Exit code 0 = pass, 1 = fail.
- The runner finds `tests/test_*.gd`. Each file extends
  `res://tests/base_test_case.gd` and defines `test_*()` methods; every
  method gets a fresh instance. Script runtime errors also fail the test.
- Asserts: `assert_true`, `assert_false`, `assert_eq` (type-strict, so
  `1000` is not `1000.0`).
- Tests reset manager state themselves and must never touch the real
  save file: SaveManager has a `save_path`, tests use a path under `user://tests/`, and the runner fails if the real save files changed during the run.
