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

## Save flow (step 3)

1. Each stateful manager implements `to_dict() -> Dictionary` and
   `from_dict(data: Dictionary) -> bool`, and registers with SaveManager.
2. Save: SaveManager builds `{ "version": N, "managers": { name: dict } }`,
   writes it to `user://save.tmp`, copies the old save to the backup,
   then replaces `user://save.json` with the temp file.
3. Load: parse JSON, check version, then validate every manager's data
   (types and ranges) before applying any of it. JSON numbers come back as
   floats, so money and quantities are converted to `int`.
4. If the save is corrupted, try the backup; if both fail, show a clear
   message and keep the current state.
5. Triggers: Save in the pause menu, and an autosave after sleeping.
   Saves never contain executable content.

## Tests

- Run: `<godot> --headless --path . res://tests/test_runner.tscn`
  (a scene, so Autoloads load). Exit code 0 = pass, 1 = fail.
- The runner finds `tests/test_*.gd`. Each file extends
  `res://tests/base_test_case.gd` and defines `test_*()` methods; every
  method gets a fresh instance. Script runtime errors also fail the test.
- Asserts: `assert_true`, `assert_false`, `assert_eq` (type-strict, so
  `1000` is not `1000.0`).
- Tests reset manager state themselves and must never touch the real
  save file: SaveManager will take a path, and tests use a test-only path.
