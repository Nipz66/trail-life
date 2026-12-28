# TRAIL LIFE v0.1 build steps

All remaining steps go on the branch step-3-save-load. I merge it into main
after steps 5, 8 and 11. Claude never commits, pushes or switches branches.
Do not start a step until the previous one passes its "Test by hand" list.

---

## Step 1: Project skeleton
Model: Opus for the plan, Sonnet for the build

Build:
- docs/ARCHITECTURE.md, max 2 pages: managers, signals, Resources, save flow
- Folder structure from GDD 7.2, only folders needed now
- Project settings: 1280x720, Compatibility renderer
- Input map from GDD 3.1, including mouse look
- Main menu: New Game, Continue (disabled), Exit
- Empty game world with light and ground
- Pause menu on Esc: Resume, Main Menu
- .gitignore for Godot 4
- tests/test_runner.tscn with one sample test

Don't build: player, money, jobs, inventory, survival.

Test by hand:
- Project opens with no errors
- New Game loads the world
- Esc pauses and resumes
- Exit closes the game

---

## Step 2: Economy
Model: Sonnet

Build:
- EconomyManager: starting balance 1000, earn, spend, can_afford
- Transaction history: id, amount, reason, resulting balance
- Refuse zero or negative amounts, and spending beyond the balance
- money_changed signal, and a small balance label in the HUD
- to_dict() and from_dict()
- Tests: earn, spend, exact balance, too expensive, invalid amount, round trip

Don't build: jobs or shop.

Test by hand:
- HUD shows Rs. 1,000 on New Game
- All tests pass

---

## Step 3: Save and load
Model: Opus for the plan, Sonnet for the build

Build:
- SaveManager: versioned JSON in user://, one slot, one backup
- Write to a temporary file first, then replace the save
- Validate version, types and ranges before applying anything
- Corrupted save: try the backup, then show a clear message
- A simple way for later managers to register their to_dict/from_dict
- Save in the pause menu; Continue enabled only with a valid save
- New Game asks before replacing an existing save
- Tests: round trip, missing file, corrupted file, backup, wrong version

JSON loads numbers as floats, so convert money back to int.

Test by hand:
- Save, close the game, Continue: the balance is the same
- Break the save file in a text editor: the game does not crash

---

## Step 4: Player and camera
Model: Sonnet

Build:
- CharacterBody3D player with a capsule placeholder
- Walk, sprint, jump, gravity, frame-rate independent
- Separate scripts for movement, camera and interaction
- SpringArm3D camera: mouse look, zoom, collision, smoothing
- E interaction with an on-screen prompt and one test object
- Greybox map: flat area, slopes, steps, walls
- Exported variables for speed, jump and mouse sensitivity
- Save and restore player position
- Release the mouse in menus, capture it in play

Don't build: energy cost for sprint (step 8) or final animations.

Test by hand:
- Movement feels good; tune the exported values
- Camera does not go through walls
- No falling through the ground
- E works on the test object
- Position survives save and load
- Measure FPS

---

## Step 5: Cafe job
Model: Opus for the plan, Sonnet for the build

Build:
- JobData Resource and JobManager
- Cafe Assistant job, full reward Rs. 1,500
- Greybox cafe counter: press E to start
- Mini-game: 5 customer orders, pick the right products, with a timer
- Mistakes lower the score, and the score sets the reward (minimum 50%)
- A unique id per shift; each id pays only once
- Result screen: score, reward, new balance
- Cancelling pays nothing
- Save completed shifts
- Tests: reward by score, double claim, cancel, round trip

Don't build: other jobs.

Test by hand:
- Play the job 3 times. Is it fun? If not, fix it before step 6.
- A perfect shift pays exactly Rs. 1,500
- Pressing buttons quickly does not pay twice

---

## Step 6: Shop and inventory
Model: Sonnet

Build:
- ItemData Resource and InventoryManager: quantity, weight, capacity, equip
- Shop with these items only:
  - Small Backpack 2,500: more capacity
  - Hiking Shoes 4,000: less energy used uphill
  - Water Bottle 500: reusable, refilled at water points
  - Flashlight 1,000: a working light when equipped
  - Tent 6,000: optional, better sleep
  - First Aid Kit 1,200: restores health
  - Food Pack 300 and Water 150: consumables
- A purchase either completes fully or changes nothing
- Inventory screen on I: use, equip, unequip, drop
- Greybox shop counter
- Tests: no money, no space, buy, equip, use at zero quantity, round trip

Shoes, food, water and first aid need survival stats. Store their values
in ItemData now and connect them in step 8. Until then, disable Use with
a short message.

Test by hand:
- Buy a bottle: the balance drops by 500 and the item appears
- Buying without enough money or space changes nothing
- The flashlight turns on
- Items survive save and load

---

## Step 7: Village
Model: Sonnet

Before this step, download low-poly packs from Kenney or Quaternius, put
them in assets/, and check each license.

Build:
- Compact village: houses, road, cafe, shop, trees, fences, trail entrance
- Move the cafe and shop counters into their buildings
- Replace the capsule with a character: idle, walk, run, jump
- The place must feel like Sri Lankan hill country: tea terraces on the
  slopes, misty layered mountains in the distance, red-earth paths, a small
  roadside kade (shop), and a railway line. Simple low-poly meshes.
- Distant mountains as simple meshes, in layers that fade into mist
- Collision on everything solid; no way to leave the map
- MultiMesh for repeated plants, and few shadow-casting lights
- docs/ASSET_LIST.md: source and license of every asset used

Don't build: a real town, NPC AI or enterable houses.

Test by hand:
- Walk every path; look for gaps and stuck spots
- Cafe and shop still work
- Measure FPS in the busiest view. Below 30: fix it before step 8.

---

## Step 8: Hiking and survival
Model: Opus for the plan, Sonnet for the build

Build:
- SurvivalManager: health, energy, hunger, hydration, all 0 to 100
- For all four stats, 100 is good and 0 is bad
- Drain rates in a Resource; draining stops in menus
- Sprinting and uphill walking use energy; at 0 the player can only walk
- Health drops slowly only when hunger or hydration is 0
- At 0 health: wake at the last checkpoint with half stats, losing no items
- Connect food, water, bottle, shoes and first aid
- HUD bars with a low-level warning
- TrailData Resource and one Easy trail, 8 to 12 minutes on foot
- Trail: start, 3 checkpoints, 1 viewpoint, 1 water point, 1 rest area,
  1 hidden discovery, finish at the campsite
- The trail keeps the Sri Lankan hill-country feel: tea terraces, misty
  layered mountains, red-earth paths, the railway line in view
- An original stone arch bridge (not a copy of a real landmark) is seen
  from the viewpoint. Simple low-poly meshes.
- Checkpoints and discoveries register once and are saved
- Tests: limits, drain, restore, empty energy, round trip

Don't build: climbing or weather.

Test by hand:
- Finish the trail with only a bottle and one Food Pack
- Survival feels light, not annoying
- Checkpoints survive save and load
- Measure FPS on the trail

---

## Step 9: Camping, day/night and the mission
Model: Opus for the plan, Sonnet for the build

Build:
- TimeManager: one game day = 20 real minutes, clock in the HUD
- Sun movement, night light, lanterns in the village and campsite
- Campsite: rent a tent or use an owned one, following CLAUDE.md
- Sleep until morning: restore energy, use some hunger and hydration, autosave
- QuestManager with one mission, "First Adventure":
  complete a cafe shift with reward > 0, buy a water bottle, reach the campsite,
  sleep, return to the village
- Current objective in the HUD, and an ending screen
- The player can keep playing after the ending
- Tests: rental price, too poor, expiry, owned tent, mission order, round trip

An objective completed early must still count.

Test by hand:
- Play the full mission from New Game
- Rent with less than Rs. 500: a clear refusal
- Night is dark but playable
- Save and load in the middle of the mission

---

## Step 10: Audit and polish
Model: Opus

First, audit only. Don't change code. Check:
- Broken signals, duplicate or circular managers
- Ways to get free money or duplicate items
- State missing from the save file
- Places where the player can get stuck
- Performance problems and missing error handling

Give a list with severity, file and suggested fix. Wait for my OK, then
fix critical and high issues only, with a test for each logic bug.

Then add, with my OK:
- Sounds: footsteps, UI, birds, night insects; one music track
- Settings: volume and mouse sensitivity
- Credits with the asset licenses

Test by hand:
- Play from New Game to the ending twice, once with save and load
- Ask one friend to play without your help and watch where they get stuck

---

## Step 11: Windows build
Model: Sonnet

Before this step, install the 4.7.2 export templates in Godot:
Editor > Manage Export Templates.

Build:
- Windows 64-bit export preset, icon, name, version 0.1.0
- Remove debug UI and test objects
- Exclude tests/ and docs/ from the export
- Export the .exe and check that it starts
- README.md with controls, and KNOWN_ISSUES.md

Never report a successful build unless the .exe was created and started.

Test by hand:
- Run the .exe from another folder, and on another PC if possible
- Play the full mission in the exported build
- Save, close, and continue