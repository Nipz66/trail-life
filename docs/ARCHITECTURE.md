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
| `tools/`      | Developer tools, never used by the game (`capture_views.tscn`) |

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
| SurvivalManager  | 8A   | Health, energy, hunger, hydration (0 to 100)     |
| TrailManager     | 8B   | Reached checkpoints, found discoveries, last checkpoint, campsite reached |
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
| `TrailData`   | id, name, difficulty, centre line control points, height profile, path width, sign interval, spots (`TrailSpot`: id, name, kind, distance along the path, side offset) |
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
  spawn point (`PlayerMovement.needs_respawn`). The map's size and fall limit
  come from its `GameMap` root (step 7).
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
- Use: food, water, first aid and the bottle work from step 8A (see Survival).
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

## Survival (step 8A)

- `SurvivalManager` (Autoload, save key `survival`) holds health, energy,
  hunger and hydration as floats 0 to 100, and an `exhausted` flag. It has no
  `_process`: `PlayerMovement._physics_process` builds a `SurvivalActivity`
  (moving, sprinting, grade, shoe multiplier, map zone) and calls
  `advance(delta, activity)`. A disabled Player node (job, shop, inventory
  screens) or a paused tree runs no physics, so nothing drains there. The
  manager calls nobody. `InventoryManager` calls it for Use; the player reads
  `InventoryManager.get_uphill_multiplier()` and passes it in.
- Numbers are in `SurvivalSettings` (`resources/survival/survival_settings.tres`),
  per second. Trail: hunger 0.06, hydration 0.12; the village (`GameMap`
  `survival_zone = TOWN`) multiplies both by 0.5. Sprinting or a climb of 10% or
  more multiplies both by 1.5. Energy: sprint -3.0, uphill -0.45 (x0.75 with
  Hiking Shoes), standing +3.0, walking on flat or downhill +0.8. Health: -0.35
  per empty hunger or hydration, +0.15 while both are above 50. Low warning at
  25. The full hike maths is in `docs/plans/STEP_8.md`.
- Grade is real movement (`get_real_velocity().y / ground speed`, on the floor,
  smoothed over 0.15 s), so terrace banks and ramps count.
- At 0 energy `can_sprint()` is false until energy is back to 15 (the player
  can always walk). `collapsed` is emitted once at 0 health; `GameWorld` fades
  out, `PlayerMovement.go_to_spawn_point()`, `restore_after_collapse()` (every
  stat 50, items and money kept), fades in and shows a message. Nothing drains
  between the collapse and waking up.
- Use: `can_apply()` refuses when every stat an item restores is already full
  (100 or within 0.5), so nothing is wasted. Food +35 hunger, Water +30
  hydration, First Aid Kit +40 health, Water Bottle +50 hydration (then empty;
  it needs a full bottle).
- `WaterSource` (Interactable, group `water_sources`): free and unlimited. One
  press refills an empty bottle, otherwise it gives +40 hydration if the player
  is thirsty (so no bottle and no money is never stuck). The village tap stands
  at (-5, 29). Its message goes to the HUD through the `used` signal.
- HUD: four `StatBar`s (icons drawn in code; they listen to SurvivalManager and
  pulse with the word LOW at 25 or below), a message line (`Hud.show_message`),
  `ScreenFade` (CanvasLayer 9, below the pause menu).
- `tools/hud_preview.tscn` saves HUD screenshots to `user://step8_screenshots/`.

## Maps and the trail (step 8B1)

- `game_world.tscn` has a `MapHost` (before the Player). `GameWorld._enter_tree()`
  puts the map named by `PlayerState.map_id` into it (`MapCatalog`: `village`,
  `trail`, explicit paths), so the map exists before the Player reads its
  limits. `change_map(id, entry)`: Player off, prompt hidden, fade out 0.25 s,
  old map removed then freed (groups never hold two maps), new map added and
  wired (counters, taps, exits), `PlayerMovement.teleport_to()` the entry, one
  physics frame (collision ready), fade in 0.25 s, Player on. A world without
  a `MapHost` (the greybox test scene) keeps its one map.
- Entries: Marker3D children of a node named `Entries`, by name
  (`GameMap.get_spawn(entry)`; `default` and unknown names give the spawn
  point). Village: `trail_gate` (0, 4.13, -54.5), facing south. Trail: `start`
  (also the spawn point), `campsite`, `cp1`, `cp2`, `cp3`.
- `teleport_to(position, yaw)`: re-reads the map's limits and survival zone,
  clears velocity and the grade, resets physics interpolation (body and model)
  and the camera (`snap_to` also resets pitch and the arm length), and writes
  the pose to PlayerState at once.
- `MapExit` (Interactable, group `map_exits`): asks the world to travel. The
  village gate (`target trail/start`, prompt "Start the Easy trail (about 9
  min)") warns once without a full bottle or a Water item
  (`InventoryManager.has_drinking_water()`); a second E within 6 s goes. The
  trail's two "Return to village" signs lead to `village/trail_gate`. Starting
  at the gate calls `TrailManager.start_hike()` (forgets the last checkpoint).
- Saves: `player` gains `"map"` (missing: village; unknown: village spawn, no
  pose, warning; not a string: rejected). Section `trail`:
  `{"checkpoints": [ids], "discoveries": [ids], "last_checkpoint": id or "",
  "finished": bool}`, validated (unique non-empty strings, last checkpoint
  among the reached ones). Still `SAVE_VERSION = 1`.
- Collapse: on the trail with a last checkpoint, wake at that entry ("...woke
  up at the last checkpoint..."); otherwise at the village spawn from any map
  ("...woke up in the village...").
- `TrailManager` (Autoload, key `trail`) is called by the trail's areas
  (`TrailCheckpoint`, `TrailDiscovery`, `TrailCampsiteArea`; mask = player
  layer) and calls nobody. Signals: `checkpoint_reached(id, first_time)` (when a
  checkpoint becomes the last one), `discovery_found(id, name)` (first time),
  `campsite_reached(first_time)` (once per hike). The world shows "Checkpoint
  reached. You can save from the pause menu.", "Discovered: <name>." and "You
  reached the campsite.". No autosave at checkpoints.
- Trail data (`resources/trails/easy_trail.tres`): 34 control points, path
  1,397 m (walk 537 s = 9.0 min at the scene's 2.6 m/s), height profile 0 to
  56 m with 570 m of it climbing at 10% or more (measured on the drawn ground
  over 5 m), checkpoints at 220, 640 and 1,050 m, water point 480 m, rest area
  830 m, the Old Stone Marker 20 m left of 1,210 m, campsite at the end.
- `TrailPath` (pure): the Catmull-Rom centre line resampled every 1 m, profile
  heights, position/tangent/yaw at a distance, bucketed nearest-sample lookups.
- `TrailShape` (pure, built once per trail and cached, about 1 s): heights on
  the 2.5 m grid of the 400 x 400 m square. A kernel average of the path's
  profile heights, narrow at the path (a level bench at the profile height)
  and wider with distance (smooth hillsides between legs), easing to the
  trail's average far away; computed per vertex near the path and on a 10 m
  grid (smoothed) further out, blended without a seam; noise relief from 5 to
  45 m off the path; level pads at the start, water point, rest area,
  discovery and campsite. Steepest slope inside the square 38 degrees; within
  6 m of the path at most 25 degrees. Outer hills to 440 m in 20 m cells.
- `TrailTerrain` (@tool): one ground mesh and its concave collision (inner and
  outer, stitched like the village), the path strip (wobbly laterite, no
  collision) and the campsite pad. `TrailFeatures` (not @tool): the start
  pillars and return sign, distance signs every 200 m ("Campsite N m" front,
  "Village N m" back, Sinhala above), checkpoint banners and areas, the water
  point (`WaterSource`) and its sign, the rest shelter (posts solid, bench and
  roof not), the discovery stone behind three boulders, the campsite sign,
  area and return sign, and a red-and-white pole on the outside of every bend
  of 35 degrees or more (30 m apart, clear of signs). Props are one mesh;
  solids are one StaticBody3D, every one at least 1.9 m tall.
- `SignBoard` has optional back texts; English without Sinhala is centred.
- Map: `half_extent` 200, walls at +-200 (inner face, 240 m tall), fall limit
  -30, `survival_zone` TRAIL. About 62k triangles and 63 draw calls (plus about
  125 for the HUD).
- Build time: cold build of the trail map 1.3 to 1.5 s in the tests, so no
  bake (the plan's limit is 2 s, tested). Entering takes about 1.3 s cold and
  0.6 s warm in a window; returning to the village about 0.7 s.
- `tools/trail_capture.tscn` (in a window) enters through the gate, walks
  through each checkpoint and onto the campsite, saves screenshots to
  `user://step8b1_screenshots/` with FPS, and times entering and returning.
  `tools/board_check.tscn` also renders the trail's Sinhala signs.

## Trail scenery (step 8B2)

- Data: `TrailZone` resources (kind FOREST, STREAM, TEA, RIDGE or CAMP; starts
  at a path distance; `barrier_distance`, the corridor's half width) in
  `TrailData.zones`: forest from 0 m, stream 400 m, tea 540 m (16 m open
  terraces), ridge 880 m, camp 1,110 m. Also `stream_points`, `waterfall_at`,
  `vista_bridge`, `vista_peak`, `vista_peak_height`. `TrailSpot.sinhala_name`
  (checkpoint banners "නැවතුම 1/2/3" above "CHECKPOINT 1/2/3").
- `TrailShape` also cuts the stream bed and the pool below the waterfall,
  levels a viewpoint platform, drops the ground beyond it and opens a valley
  toward the bridge in the outer hills.
- `TrailCorridor` (pure, cached, about 0.02 s): the walkable area, a union of
  per-zone bands around the path plus pockets (start, campsite, pool,
  viewpoint platform and the 28 m slope in front of it, the discovery passage
  and its clearing). Its outline, minus the map edge, gives the barrier lines.
  Queries: `is_walkable_area`, `is_near_path` (5.5 m, trees),
  `is_on_path_edge` (2.3 m, low plants).
- `TrailScenery` (seed 8802): continuous concave-polygon walls 0.8 m thick
  along every barrier line, at least 1.9 m over the ground up to 2 m either
  side (so no jump clears them); dressed as thicket, boulders, banks, scrub or
  rock faces by zone. Stream ribbon, pool, waterfall rock (solid) and sheet,
  footbridge (visual), trees on a jittered grid outside the 5.5 m clearance
  and the viewpoint's view cone, tea rows, ferns and grass, viewpoint rail.
  Meshes `SceneryNorth`, `ScenerySouth` (no shadows) and `Trees` (shadows).
  `placements` lists what was placed (for tests).
- `TrailVista` (@tool): a wider `DistantScenery` (peak from the trail data)
  and one `VistaMesh`: hazed hillside, the ravine, the railway on its ledge
  and the two-arch stone bridge. `bridge_point()`, `railway_point(across)`.
- The water point is a hill spring (`WaterSource.spring`): mossy rock, trough
  and bamboo spout; the rock is solid. The Old Stone Marker sits at the end of
  a short bent passage behind boulders and plants; a small cairn at the
  passage mouth is the hint from the path.
- Ground colour shifts by zone (`TrailTerrain`).
- Numbers: about 222k triangles, 75 draw calls (+125 HUD = 200). Cold build
  1.4 to 1.7 s. Shortest walkable route start to campsite 1,212 m (86.7% of
  the 1,397 m path).
- `tools/capture_views.tscn -- --trail` captures only the six trail views and
  a sprint, to `user://step8b2_screenshots/`.

## Player character (step 7B)

- `player.tscn`: `Model` (`PlayerModel`, `scripts/player/player_model.gd`) holds
  `Character`, the Quaternius FBX scaled to 1.75 m (0.3162, turned 180 degrees
  because the FBX faces +Z and the player faces -Z; soles on the body origin).
  The collision capsule is unchanged. The material is
  `villager_material.tres` (derived palette: off-white shirt, dark trousers).
- Clips used: Idle, Walk, Run, Jump (names `Human Armature|...`). Idle, Walk
  and Run are set to loop at runtime. There is no fall clip, so falling holds
  the jump tuck pose (clip time 0.3 to 0.4 s; 0.12 s after a jump). The Jump
  clip has the hips rising about 1 m baked in; `PlayerModel` flattens the hips
  height in every key because the physics body does the rising.
- Poses come from the body's velocity and floor state: idle below 0.15 m/s,
  Walk below `run_from_speed` (3.5 m/s, set in `player.tscn`), Run above (0.4 m/s
  hysteresis), jump pose in the air
  after 0.08 s (at once when rising). Clips cross-fade (0.18 s, landing 0.12 s)
  and speed_scale = ground speed / clip speed (Walk 1.60 m/s, Run 5.25 m/s,
  measured from the speed of the foot's contact point with `tools/model_preview`;
  the 7B values 1.57 and 4.17 were measured at the ankle and were wrong for Run).
  Walking (2.6 m/s, set in `player.tscn`) plays Walk at 1.63x, sprinting
  (6.0 m/s) plays Run at 1.14x.
- When a screen disables the Player node, `NOTIFICATION_DISABLED` makes the
  model snap to the first idle frame before it freezes. A paused game does not
  send it, so the pose stays frozen mid-step.
- The model stops being drawn (it still casts its shadow) when the camera is
  closer than 1.0 m to the chest, and returns beyond 1.25 m.
- `tools/model_preview.tscn` saves idle/walk/run/jump screenshots to
  `user://step7b_screenshots/` and prints the planted-foot speed.

## Village (step 7)

- `game_world.tscn` loads `scenes/world/village.tscn` into its `MapHost` (step
  8B1, see Maps and the trail). The greybox map is
  kept as a test world: `scenes/main/greybox_test.tscn` (same wiring), run it
  from the editor. It is not reachable from the menus.
- Every map root is a `GameMap` (`scripts/world/game_map.gd`, group
  `game_map`) with `half_extent` and `fall_limit`; the spawn point is a child
  `Marker3D` in the group `spawn_point`. The player reads both on spawn, so the
  step 8 trail map brings its own. Village: half extent 61, fall limit -10.
- Saved position check: if a saved pose is in bounds, the player is placed
  there and, on its first physics tick (large collision shapes cannot be
  queried earlier), `PlayerMovement.is_start_clear()` tests it: a capsule
  0.34 m wide and 1.4 m tall, lifted 0.25 m off the feet (so standing on a
  floor or slope never counts), must touch no layer-1 geometry, and a ray must
  find ground below. Otherwise the player goes to the spawn point.
- Layout (x east, z south, metres). Playable square 120 x 120, invisible walls
  at +-60 (2 m thick, -20 to +60 high). Flat plateau y = 0 for |x| <= 33,
  -30 <= z <= 45.

  ```
  z=-60  ---------------- invisible wall ------------------
  z=-57.5            [closed trail gate] y 4.6, walls to the edge
         tea terraces  |  trail ramp (red earth, 2.5 m)  |  tea terraces
  z=-24  ====== railway (ballast bed 0.3 m, level crossing x=0) ======
  z=-6   House3 (-14)    road 5 m (bends to x 1.1)   House4 (14)
  z=14   Cafe (-8.5) 9x6 + veranda   Kade (7) 5x4 + awning
  z=15   House5 (-23)          cross lane z=23       House6 (22)
  z=32   House1 (-13)    SPAWN (0, 0.05, 32), faces north    House2 (13.5)
  z=45..60  gentle grass rise; road bends east and leaves south (wall)
  ```
  The road and trail follow one line, `TerrainShape.axis_x(z)` (a smooth
  cubic through `AXIS_POINTS`): x = 0 at the spawn, at the crossing and on
  the trail ramp, a slight bow north of the shops, a bend east past z = 36
  and out of sight behind a hill. Outside the map the hills along the road
  and the trail fall to 35% in wide saddles (6 to 55 m from the line), not
  narrow cuts.
  Terraces east and west of |x| = 33 and north of z = -30: 1.5 m banks rising
  0.75 m (27 degrees) and 3 m flat treads, aligned to the 1.5 m mesh grid.
  Railway cutting blends over 10 m. Every slope inside is under 40 degrees
  (tested). Ledges the player walks onto are at most 8 cm (veranda floors);
  anything else is a wall or at least 1.9 m tall (gate walls 2.4 m).
- Built in code (generated nodes have no owner, so they are never saved into
  scenes; the scripts are `@tool`, so the editor shows the village):
  `TerrainShape` (pure height functions), `VillageTerrain` (1.5 m cells inside
  the square, 6 m outside to 150 m, stitched without cracks; one concave
  collision shape from the same triangles; road and laterite paths as
  strips 2-3.5 cm above it, no collision), `VillageBuilding` (walls, plinth, hip or shed roof,
  veranda, shop front; core collision is one solid box, so buildings are not
  enterable), `VillagePlants`, `VillageProps`, `Railway`, `TrailGate`,
  `SignBoard`, `DistantScenery`, `CounterGoods`. `MeshKit` builds
  flat-shaded, vertex-coloured meshes; one mesh per building.
- Lanes (`VillageTerrain.LANES`): each names its building, starts in the
  middle of the road (the road is drawn on top, so there is no square end or
  gap), follows a Catmull-Rom curve with slightly uneven edges and patchy
  laterite colour, and ends under that building's veranda floor (tested).
  The cafe and kade have short aprons.
- Tea: two rows along the contour of every 3 m tread (0.8 m and 2.2 m into
  it), bushes 0.72 m apart; where terraces meet, the higher terrace owns the
  spot. Trees: eucalyptus on the terraces; coconut palms, banana clumps and
  jackfruit-like round trees by the houses; outside the map round trees and
  eucalyptus nearby, pines only 35 m or more past the edge.
- Props (`VillageProps`, one mesh): power poles west of the road with wires
  and three service drops, a three-wheeler (4.9, 26.8), a bicycle on House2,
  a clothes line behind House1, flower pots on the verandas, a king coconut
  stand by the kade (4.4, 10.2). Only poles, the three-wheeler, the stand and
  the clothes-line posts collide, each a solid at least 1.9 m tall.
  `CounterGoods` puts goods on both counters (one mesh each, no collision).
- Distant scenery: four blue rings (fog off; the haze is in the colours),
  mist bands low between them and in the saddles, and the landmark peak
  (original: sharp summit, notch, lower west shoulder) at (80, -695), 170 m
  high. The rings dip around it, and it sits 13 to 14 degrees up from the
  spawn and the gate, inside the default camera view (tested).
- Tonemap: linear (`tonemap_mode = 0` in `game_world.tscn`). Filmic roughly doubled
  the brightness and saturation of the palette colours; linear shows them close to
  their swatch values in sun.
- Lighting: `WorldLighting` (in `game_world.tscn`) applies a `LightingProfile`
  (`resources/lighting/morning.tres`: sun colour, energy, direction, sky,
  ambient, fog) to the Sun and Environment. Those values live only in the
  profile; step 9 adds more profiles. Fog is depth fog (clear to 45 m); height
  fog was tried and fogged the plateau, the lowest ground.
- Colours: `VillagePalette` has 12 swatches (RED_EARTH is laterite #9A5B3C); everything uses them or their
  shades. Vertex colours are stored as the sRGB swatch values: the
  Compatibility renderer converts them itself (a double conversion made laterite
  strong red and tarmac near black; `tools/colour_check` proves the pixels match). Counters and the sky copy the hex values.
- Counters: the cafe and shop counters stand on the veranda in front of each
  building's shop opening (same scripts and groups as before). The gate
  leaves are a `MapExit` to the trail (step 8B1, see Maps and the trail).
- Signs use Label3D with the system font fallback for Sinhala. Boards are
  2.4 x 0.95 m by default with the posts behind them; text scales with the
  board height.
- Rendering budget: 250,000 triangles and 200 draw calls for the whole
  village including terrain (tested from the scene), and at least 60 average
  FPS in every capture view. One shadow light (the Sun: 2 blended splits,
  42 m, 2048 atlas, soft filter quality 3, blur 1.5). Tea bushes are
  MultiMeshes in 30 m tiles (visible to 110 m) with no shadows and no
  collision; trees inside the map have trunk collision.
- `tools/capture_views.tscn` (run in a window) measures FPS at fixed views
  and during a sprint, and saves screenshots to `user://step7_screenshots/`.
  Camera input is switched off while it runs, so every view uses the default
  distance and pitch.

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
- Test methods may `await` (the runner awaits each one), for example a
  physics frame after adding a scene. The runner starts one frame after its
  own `_ready()`, so tests can add scenes to the root.
- Tests reset manager state themselves and must never touch the real
  save file: SaveManager has a `save_path`, tests use a path under `user://tests/`, and the runner fails if the real save files changed during the run.
