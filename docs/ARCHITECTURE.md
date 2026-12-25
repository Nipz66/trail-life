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
| JobManager       | 5    | Shift state, tray, timer, unique shift ids, completed shifts |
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
signal item_added(item_id: String, quantity: int)       # InventoryManager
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
| `ItemData`    | id, name, price, weight (whole grams), category, stackable, equip slot, capacity bonus, effect values |
| `InventorySettings` | base capacity (3,000 g), stack limit (20) |
| `ProductData` | id, name, icon shape, colour, accent colour             |
| `JobData`     | id, name, full reward, minimum reward percent, products, items per order (its length is the order count), base and per-item seconds, feedback seconds |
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

## Cafe job (step 5)

- `JobRules` (static, no nodes) holds the rules: order check (order of items
  does not matter, extra or missing items are wrong), order generation, time
  limit, score and reward. `JobManager` holds one shift's state and the saved
  list of completed shifts. The UI holds neither.
- Shift: ORDER (timer runs) -> FEEDBACK (answer shown) -> next customer ...
  -> done. Orders grow 1, 1, 2, 2, 3 items, all from `cafe_assistant.tres`.
- Score = share of ordered items served in correct orders (0 to 100, rounded
  down). Reward = 0 if no order was correct, else from `min_reward_percent` of
  the full reward (score 0) up to all of it (score 100), integer maths, rounded
  down. Wrong and late orders count the same.
- Each shift gets an id from a saved counter. The shift ends (state IDLE, id
  cleared) before the reward is paid, so it can pay only once. Cancel,
  leaving the world, New Game and loading all end a shift without pay. A
  running shift is never saved. Save section `jobs`:
  `{"next_shift_id": int, "completed": [{id, job_id, score, reward}]}` (last
  50). A save without it loads with defaults.
- Timer: `JobManager` is pausable and ticks in `_process` (frame delta capped
  at 0.25 s), so the game's pause stops it. `set_timer_held()` stops it while
  the "Quit shift?" question is open.
- Job screen (CanvasLayer 5, below the pause menu on layer 10): opening it
  sets the Player's `process_mode` to DISABLED (movement, camera and E stop),
  frees the mouse and hides the HUD prompt. Closing (Done, or a confirmed
  quit) reverses all of that. Keys 1 to 9 toggle products and Enter serves;
  they are read in `_input` and marked handled, and the buttons take no
  keyboard focus, so one press acts once.
- Esc: opens the pause menu (it never cancels a shift); Resume keeps the
  mouse free while the job screen is open (`capture_mouse_on_resume`). While
  the quit question is open, Esc closes only the question. Losing window focus
  opens the pause menu as usual. Pause menu Save during a shift saves the
  game without the shift and says so.

## Shop and inventory (step 6)

- `ItemCatalog` (static) lists the 8 items (explicit paths, so it works in an
  export) and the `InventorySettings`. The shop sells everything in it.
  `InventoryManager` keeps `carried` (id -> quantity) and `equipped`
  (slot -> id). Slots: back, feet, hand. Equipped items use no capacity.
- Capacity = base + the bonus of equipped items. Weights are whole grams (the
  bottle is 1,000 g full or empty). The Tent (3,500 g) is over the base, so it
  needs the Small Backpack; no special rule, just weight.
- Only food, water and first aid stack. A second copy of anything else is
  refused (an equipped copy counts).
- Every action works on copies, checks the room rule, and only then commits,
  so a refusal changes nothing. `buy_item` checks item, stacking, room and
  money first, then spends and adds together. An item with an equip slot is
  equipped at once if the slot is empty, and the room check uses that result.
- Room rule: fine if everything fits after the change. A save that was over
  capacity may still make changes that do not make it worse.
- Unequipping counts the item's own weight again (the backpack too). Dropping
  the backpack counts only the rest. Both refuse if the rest would not fit.
- Refusal messages: tent with an owned but unequipped backpack says "Equip
  your Small Backpack first."
- Use: food, water and first aid are refused with a message until step 8.
- Bottle: saved as `bottle_full`. Flashlight: F calls `toggle_flashlight()`,
  which refuses unless it is equipped; unequipping or dropping turns it off.
  The on/off state is not saved.
- Save section `inventory`: `{"items": {id: qty}, "equipped": {"back", "feet",
  "hand": id or ""}, "bottle_full": bool}`. A save without it loads empty.
  Unknown ids are skipped with a warning. A save over capacity (or over the
  stack limit) loads with a warning, so changing weights later cannot break
  saves. Wrong types, bad quantities, an item in two places, or an item in the
  wrong slot reject the section.
- Screens: `ModalScreen` is the base of `JobScreen`, `ShopScreen` and
  `InventoryScreen`. `game_world.gd` freezes the world (Player disabled, HUD
  prompt hidden, mouse free, `capture_mouse_on_resume` off) in one pair of
  functions for all of them, and lets only one screen be open. Esc opens the
  pause menu; while a question (quit, drop) is open Esc closes only it. I opens
  and closes the inventory. The shop counter is an `Interactable` in the group
  `shop_counters`.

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
