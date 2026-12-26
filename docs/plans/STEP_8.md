# Step 8 plan: survival (8A) and the trail (8B)

Approved by the owner. A new thread can build 8B from this file alone. Read
CLAUDE.md and docs/ARCHITECTURE.md first. Rules from CLAUDE.md still apply: one
responsibility per Autoload, signals between managers, Resources for data,
`to_dict()`/`from_dict()` on stateful managers, no game logic in UI, never
commit, wait for the owner's OK before each part.

Parts, with a stop after each:
- 8A: survival, tested in the village (status at the end of this file).
- 8B: the trail, built in two parts:
  - 8B1, a playable trail with simple shapes: map switching with a fade,
    the map id in the save, teleport, the gate and its no-water warning; the
    trail terrain and path, map edges, signs, checkpoints, the water point,
    the rest area, the discovery, the campsite pad and the return signs; a
    collapse wakes the player at the last checkpoint with a message that
    says so; every path, stuck, save and map test.
  - 8B2, scenery, only after the owner has tested 8B1: forest, tea, the
    stream and waterfall, the viewpoint with the peak, the railway and the
    stone arch bridge, props, screenshots and FPS.

Owner's rules for 8B (added with the split):
- Sinhala sign text sits above the English. Campsite "කඳවුරු බිම", Village
  "ගම", Water "වතුර", Return to village "ගමට ආපසු".
- The walk speed is read from `player.tscn`; the walk stays at 8 to 12 min.
- The path winds with changing views, never a long straight line. At every
  bend the way forward is clear.
- Report the time to enter the trail and to return, in seconds.
- Both directions work: the player can walk back to the start and return to
  the village there.

## Decisions (final)

- Speeds, set in `scenes/player/player.tscn` (the script defaults 4.0 and 7.0
  stay as they are, the scene overrides them):
  `walk_speed = 2.6`, `sprint_speed = 6.0` on the Player, `run_from_speed = 3.5`
  on `Model`. Tests read the speeds from the scene, never from constants.
  Walk clip at 2.6 m/s: speed scale 2.6 / 1.60 = 1.63. Run clip at 6.0 m/s:
  6.0 / 5.25 = 1.14. Both are inside the allowed 0.5 to 2.0 range, so no foot
  slide (contact-point speed checked with `tools/model_preview`).
- Extras, all approved: health regenerates +0.15/s while hunger and hydration
  are both above 50; sprinting resumes at 15 energy after exhaustion; at the
  gate a no-water warning needs a second E within 6 s; no autosave at
  checkpoints (CLAUDE.md allows only the pause menu and sleeping).
- Save stays at `SAVE_VERSION = 1`. New sections (`survival`, `trail`) are
  optional, like `inventory`: a save without them loads defaults.
- Starting money is Rs. 1,000 and the bottle is bought full, so Bottle (Rs. 500)
  plus Food Pack (Rs. 300) = Rs. 800 is affordable at the start.

## Drain numbers

Rates live in `SurvivalSettings` (a Resource), per second, for the trail. The
village multiplies hunger and hydration by 0.5 (`village_drain_multiplier`).
The map says which one applies: `GameMap.survival_zone` (TOWN or TRAIL).

| Stat | Rule | Per second |
| ---- | ---- | ---------- |
| Hunger, trail | always | -0.06 |
| Hydration, trail | always | -0.12 |
| Hunger / hydration, village | trail rate x 0.5 | -0.03 / -0.06 |
| Both, sprinting or uphill | effort multiplier x 1.5 | |
| Energy, sprinting | cost | -3.0 |
| Energy, uphill (grade 10% or more, on the floor) | cost, x0.75 with Hiking Shoes | -0.45 / -0.3375 |
| Energy, standing | recovers | +3.0 |
| Energy, walking flat or downhill | recovers | +0.8 |
| Health, per empty hunger or hydration | loses | -0.35 |
| Health, hunger and hydration both above 50 | regenerates | +0.15 |

Other numbers: low warning at 25 or below; sprint blocked at 0 energy and
allowed again from 15; collapse wakes the player with every stat at 50, all
items and money kept. Village: hydration 100 to 0 in 28 min, hunger in 56 min.

Items: Food Pack +35 hunger, Water +30 hydration, First Aid Kit +40 health,
Water Bottle +50 hydration (then empty). Use is refused, and nothing is spent,
when every stat the item restores is already 100. Bottle use also needs a full
bottle.

## Maths for one full hike

Trail: 1,400 m of path, 570 m of it uphill (grade 10% or more), 830 m flat or
downhill. The longest unbroken climb is about 150 m.

- Walking at 2.6 m/s: 1,400 / 2.6 = 538 s = 9.0 min.
- Uphill 570 / 2.6 = 219 s. Flat or downhill 830 / 2.6 = 319 s.
- Stops: water point 20 s, rest area 30 s, viewpoint 30 s, discovery 10 s =
  90 s. Total 628 s = 10.5 min.

Full player (100 / 100), uses nothing:
- Hydration: 0.12 x 628 = 75.4, plus effort 0.5 x 0.12 x 219 = 13.2, total
  88.6. Finishes at **11.4**.
- Hunger: 0.06 x 628 = 37.7, plus 0.5 x 0.06 x 219 = 6.6, total 44.3.
  Finishes at **55.7**.
- Energy, walking only: the worst climb of 150 m is 58 s, costing 0.45 x 58 =
  26 energy (19.5 with shoes). Flat walking and stops refill it. Walking alone
  never exhausts the player. Sprinting from full lasts 100 / 3.0 = 33 s, about
  200 m at 6.0 m/s.

Worst start, 10 hydration and 10 hunger, with one bottle, one Food Pack and
the water point:
- Hydration: drink the bottle at the start (+50 = 60). At the water point
  (480 m, 185 s, drained 25.6) it is 34.4, the lowest point. Refill and drink
  again (+50 = 84). It ends at 10 + 50 + 50 - 88.6 = **21.4**.
- Hunger: eat the Food Pack early (10 + 35 = 45). Hunger only falls, so the
  end is the lowest: 45 - 44.3 = **0.7**. It finishes, but with almost no
  margin: any long stop makes hunger reach 0 and costs health slowly (0.35/s,
  health 100 lasts 286 s). Say so in the known issues.
- With one stat at 0, health 100 lasts 286 s (4.8 min); both at 0, 143 s.

## 8A: survival (village)

- `SurvivalManager` (Autoload, key `survival`): four floats 0..100, an
  `exhausted` flag. No `_process`: `PlayerMovement` calls
  `advance(delta, activity)` from `_physics_process` (delta capped at 0.25 s).
  Menus, pause and the job/shop/inventory screens never drain, because the
  Player node is disabled or the tree paused, so nothing ticks.
- `activity`: moving, sprinting, uphill (grade measured from real movement),
  `uphill_multiplier` (from `InventoryManager`, read by the player, so the
  managers never call each other in a loop), `zone` (from `GameMap`).
- `can_sprint()`: energy above 0 and not exhausted. Exhausted starts at 0 and
  ends at 15. At 0 the player can only walk (walking uphill costs nothing more).
- Signals: `stat_changed(stat, value)`, `stat_low_changed(stat, is_low)`,
  `collapsed`. Failed actions return a Dictionary `{ok, message}`.
- Direction of calls: Player -> SurvivalManager and InventoryManager;
  InventoryManager -> SurvivalManager (Use only). SurvivalManager calls nobody.
- `InventoryManager.can_use/use_item` work; `get_uphill_multiplier()` reads the
  equipped feet item.
- `WaterSource` (Interactable): refills an empty bottle; with no bottle (or a
  full one) it lets the player drink if hydration is below 100. Free and
  unlimited. A tap in the village now, the water point on the trail later.
- HUD: four `StatBar`s (icon drawn in code, bar, pulses and shows text at 25
  or below) and a message line (`Hud.show_message`). Display only.
- `ScreenFade` (CanvasLayer): used by the collapse now and by map changes in 8B.
- Collapse: `GameWorld` fades out, places the player at the village spawn (8B:
  the last checkpoint if there is one), calls
  `SurvivalManager.restore_after_collapse()` (all stats 50), fades in, shows a
  message.
- `GameMap.survival_zone` (TOWN, TRAIL). The village is TOWN.

8A files: new `scripts/systems/survival_manager.gd`,
`scripts/data/survival_settings.gd`, `resources/survival/survival_settings.tres`,
`scripts/world/water_source.gd`, `scripts/ui/stat_bar.gd`,
`scripts/ui/screen_fade.gd`, `scenes/ui/screen_fade.tscn`,
`tests/test_survival.gd`. Changed: `project.godot`, `player_movement.gd`,
`player_model.gd` (comments only), `player.tscn` (speeds), `game_map.gd`,
`inventory_manager.gd`, `water_bottle.tres`, `hud.gd`, `hud.tscn`,
`game_world.gd`, `game_world.tscn`, `village.tscn`, `tests/test_inventory.gd`,
`tests/test_player_model.gd`, `tools/model_preview.gd`, docs.

## 8B: the trail

### Maps

- `game_world.tscn` gets a `MapHost` node (first child, before the Player).
  `GameWorld._enter_tree()` instantiates the map named by `PlayerState.map_id`
  into it, so the map exists before the Player's `_ready()` reads its limits.
- `MapCatalog` (static, explicit paths like `ItemCatalog`): `village`, `trail`.
- `GameWorld.change_map(id, entry)`: Player disabled and input locked, fade
  out (0.25 s), free the old map (`remove_child` + `free()` so the
  `game_map` and `spawn_point` groups never hold two maps), add the new one,
  teleport, fade in (0.25 s).
- `GameMap` gets `get_spawn(entry: StringName)` (entry markers by name:
  `default`, `trail_gate`, `start`, `campsite`, one per checkpoint).
- `PlayerMovement.teleport_to(position, yaw)` is public and does everything
  `_place` does: sets the pose, clears velocity, **resets camera and physics
  interpolation** (`reset_physics_interpolation()` on the body, which reaches
  the model, plus `camera_rig.snap_to(yaw)` and the spring arm length), and
  re-reads the map limits (`half_extent`, `fall_limit`, `survival_zone`). A test
  checks that right after a teleport the camera is at the pivot and the
  interpolated and real transforms are equal, so nothing streaks.
- `PlayerState` saves `map_id` inside the `player` section (`"map": "trail"`).
  A missing id means `village`. An unknown id loads the village spawn with a
  warning and no pose.

### Entering must take under 3 seconds on this laptop

Measure from the E press to the player getting control: fade out 0.25 s +
build + fade in 0.25 s. Generating the trail (terrain mesh and collision,
plants, props) is timed in a test on this machine (Ryzen 5 7520U) and printed.
If the build alone is over 2 s, bake it: a tool `tools/bake_trail.gd` writes
the terrain and collision to `resources/baked/trail_terrain.res` and a
checksum of `TrailData`, a test fails if the bake is out of date, and the map
loads the baked data. Decide from the measurement, not before it.

### The map and the path

- 400 x 400 m playable square (`half_extent = 200`), 2.5 m terrain cells (about
  51k triangles), invisible walls at the edge like the village.
- `TrailData` Resource (`resources/trails/easy_trail.tres`): id, name,
  difficulty, centreline control points (x, z), path width, then checkpoints,
  discoveries and features as distances along the path.
- Path 1,400 m, 570 m uphill. The terrain is graded as a bench around it.
  Slopes 40 degrees or less everywhere inside the map. Nothing that is not a
  slope is lower than a wall: solids are at least 1.9 m tall, ledges at most
  8 cm. No cliff touches the path.
- Order along the path (metres): Start 0; sign every 200 m (200 to 1,200);
  CP1 220 (forest); water point 480 (stream, plunge pool, 2.4 m waterfall as a
  solid rock face with water mesh, flat footbridge); CP2 640 (tea terraces);
  rest area 830 (shelter, bench); CP3 and viewpoint 1,050 (open ridge, rail
  along the drop; the landmark peak, a railway, and an original two-arch
  stone bridge with unequal arches on a central rock pier); hidden discovery at
  about 1,210 (an old stone trail marker 20 m off the path behind boulders,
  no sign, registers within 2.5 m); campsite 1,400 (flat pad, empty until
  Step 9).
- Signs use `SignBoard`: front "Campsite 1,200 m" (Sinhala line above), back
  "Village 200 m". `SignBoard` gets a separate back text. Check that the
  Sinhala glyphs are not clipped (`tools/board_check`).
- Return signs (Interactable, "Return to village"): at the trail start (arrive
  at the village gate, entry `trail_gate`) and at the campsite (skips the walk).
- Gate: prompt "Start the Easy trail (about 9 min)". If the player has no full
  bottle and no Water item, the first E shows "You have no water. You can fill
  a bottle at the tap in the village. Press E again within 6 s to go anyway.";
  the second E goes. Never blocks.
- Checkpoints (`TrailCheckpoint`, Area3D) and the discovery (`TrailDiscovery`)
  register once through `TrailManager` and are saved. At a checkpoint the HUD
  message is exactly: **"Checkpoint reached. You can save from the pause menu."**
  The discovery message: "Discovered: <name>."
- `TrailManager` (Autoload, key `trail`): reached checkpoint ids, found
  discovery ids, `last_checkpoint`, `finished` (arrived at the campsite; Step 9
  needs it). Signals `checkpoint_reached(id, first_time)`, `discovery_found`.
  Collapse on the trail wakes the player at the last checkpoint; with none, at
  the village spawn (any map).
- Scenery: forest (MultiMesh batches), tea terraces, eucalyptus, tree ferns, a
  stream with a small waterfall, open ridge. Same `VillagePalette`, `MeshKit`,
  lighting. Reuse the village plant builders where possible. `Railway` and
  `DistantScenery` get parameters so the village stays identical (village tests
  guard it).
- `capture_views`: six trail views (start, forest, stream and waterfall, tea,
  viewpoint, campsite). At least 60 average FPS in each; 250k triangles and
  200 draw calls.

### Tests for 8B

- Path length 1,350 to 1,450 m; walk time at the scene's `walk_speed` is 8 to
  12 min; 570 m uphill within 5%; ids unique; exactly 3 checkpoints.
- The whole path is walkable: a physics walker (CharacterBody3D with the
  player's capsule and `walk_speed`) follows every sample from start to
  campsite, never stuck, never below the ground.
- Stuck scan (reuse the village scan as a shared helper) over the trail,
  including the waterfall pool.
- Edge walls hold; fall limit; slopes; budget (triangles, draw calls).
- Checkpoints and discoveries register once and survive a save round trip;
  last checkpoint respawn; old saves load the village; `map_id` round trip.
- Teleport resets camera and interpolation. Entry time printed (under 3 s).
- No-water warning needs the second press; with water it goes at once.

## Test by hand (both parts)

See the final report of each part.

## Status

- 8A: built (2026-12-26 session). Differences from the plan above:
  - Calibration: the 7B clip speeds were measured at the ankle and were wrong
    for Run. Re-measured at the foot's contact point: Walk 1.60 m/s, Run
    5.25 m/s (scales at 2.6 and 6.0 m/s: 1.63 and 1.14; contact speed within 1%
    of ground speed).
  - The village tap is at (-5, 29); `WaterSource` has no `@tool`.
  - `PlayerMovement._go_to_spawn_point` is now public `go_to_spawn_point()`;
    8B adds `teleport_to()` next to it (both share `_place`).
  - `ScreenFade` is in `game_world.tscn` and `greybox_test.tscn`.
  - HUD draw calls rose from about 90 to about 125 (the bars are canvas
    items); still far under the 200 budget, but count them in the 8B budget.
  - `tools/capture_views` freezes the body, so the model stands in the jump
    pose in its screenshots.
- 8B1: built (2026-12-27 session), waiting for the owner's test. Differences
  from the plan above:
  - Path 1,397 m on 34 control points in four east-west sweeps (start at the
    south edge, campsite in the north-east). The height profile climbs and
    dips inside each sweep so neighbouring legs stay close in height; it has
    628 m of 11-15% climbs in the data, which the drawn ground rounds to
    570 m at 10% or more (that is what the test measures). Ground heights
    0 to 56 m; the ridge at checkpoint 3 is 49 m.
  - Building the trail takes 1.3 to 1.5 s cold (ground shape about 1 s), so
    there is no bake. A test fails if it passes 2 s.
  - Every sharp bend (35 degrees or more over 20 m) gets a red-and-white pole
    on its outside (or has a sign or feature right there); tested.
  - `TrailManager.start_hike()` runs when the player enters at the gate: the
    last checkpoint is forgotten (reached ones stay), so a collapse before the
    first checkpoint of a new hike wakes the player in the village. The
    checkpoint message shows whenever a checkpoint becomes the last one; the
    campsite message ("You reached the campsite.") once per hike.
  - The checkpoint banner has no Sinhala line (no text was given for it);
    English-only boards centre their text.
  - The rest-area bench has no collision (it is lower than a wall); its posts
    are solid.
  - The water point is the village tap model for now (8B2 adds the stream).
  - The stuck scan along the trail covers 26 m either side of the path on a
    1 m grid (72k cells); the rest of the map is open ground, covered by the
    slope test.
  - `tools/trail_capture.tscn` takes the 8B1 screenshots; the six trail views
    in `capture_views` stay for 8B2.
- 8B2: built (2026-12-27 session), waiting for the owner's test. Differences
  from the plan above and additions:
  - Barriers (thicket, boulders, banks, rock faces, the stream) along a
    walkable corridor stop shortcuts between the legs: shortest walkable route
    1,212 m of 1,397 m (86.7%), tested on a 1 m physics grid.
  - Five zones: forest, stream and waterfall, open tea terraces, ridge with
    the viewpoint, campsite. The railway is not a separate resource; the
    distant railway and stone bridge are built by `TrailVista` from
    `TrailData.vista_bridge`.
  - The water point is a hill spring with a bamboo spout, moved to the uphill
    side of the path. Checkpoint banners are 4.6 x 0.95 m with "නැවතුම N".
  - The stuck scan now covers 45 m either side of the path and also checks
    that nobody gets past a barrier and that the campsite, viewpoint, water
    point and discovery are reachable. The slope test only covers the
    walkable area (the valley and the drop beyond the viewpoint are steeper).
