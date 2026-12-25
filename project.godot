# TRAIL LIFE

> CLAUDE.md overrides this file when they disagree.

## Game Design Document (GDD) – Version 1.0

**Tagline:** Earn. Explore. Survive. Discover.

**Genre:** Life Simulation / Hiking Adventure / Exploration / Survival\
**Platform:** Windows PC\
**Engine:** Godot 4.x\
**Language:** GDScript\
**Visual Style:** Stylized Low-poly 3D\
**Camera:** Third-person\
**Game Mode:** Single-player, offline-first\
**Target:** Indie PC game / Advanced software engineering portfolio project

---

# 1. GAME VISION

## 1.1 Overview

TRAIL LIFE is a third-person open-world adventure and life simulation game set in Sri Lanka.

Players control a young male traveller who wants to explore the country despite having limited money.

To fund his adventures, he must:

- Find part-time jobs.
- Earn and save money.
- Purchase travel equipment.
- Manage food, water and energy.
- Travel between destinations.
- Explore hiking trails.
- Discover hidden locations.
- Camp and survive outdoor adventures.
- Unlock new regions and achievements.

The game focuses on the journey rather than simply reaching a destination.

## 1.2 Core Design Philosophy

1. Exploration should feel rewarding.
2. Money should have meaningful value.
3. Equipment should influence gameplay.
4. Jobs should be enjoyable mini-games, not repetitive chores.
5. Hiking should feel like an adventure.
6. The environment should make players curious.
7. Progress should come from player decisions.

## 1.3 Main Gameplay Loop

**Work → Earn → Save → Purchase → Travel → Explore → Return → Upgrade → Repeat**

---

# 2. STORY AND WORLD

## 2.1 Main Character

Working name: Nimal

Character profile:

- Young Sri Lankan male.
- Interested in hiking, photography and travelling.
- Starts with limited money.
- Lives in a small village.
- Owns an old smartphone and basic clothes.
- Dreams of exploring Sri Lanka.

The player can customize:

- Hairstyle.
- Clothing.
- Backpack.
- Shoes.
- Accessories.

## 2.2 Starting Story

The game begins in a small Sri Lankan village.

Nimal has always wanted to travel around Sri Lanka, but he does not have enough money.

One morning, he decides to save money, purchase hiking equipment and begin his journey.

He discovers a small cafe offering part-time work.

This becomes the beginning of his adventure.

## 2.3 World Design

The game world is inspired by real Sri Lankan environments.

Initial regions:

| Region         | Environment              | Gameplay               |
| -------------- | ------------------------ | ---------------------- |
| Village        | Houses, shops, roads     | Jobs and shopping      |
| Ella           | Green hills and trails   | Hiking and exploration |
| Mountain Area  | Rocky slopes and forests | Challenging hiking     |
| Waterfall Area | Waterfalls and rivers    | Exploration            |
| Camping Area   | Forest campsite          | Rest and survival      |

The first playable world should be approximately 1–2 km² of designed gameplay space, not a full geographical reconstruction.

## 2.4 Environment and Atmosphere

- Tropical vegetation.
- Tea plantations.
- Mountain landscapes.
- Village houses.
- Railway scenery.
- Waterfalls.
- Forest trails.
- Small local shops.
- Campsites.

Environmental systems:

- Day and night cycle.
- Dynamic lighting.
- Rain and fog.
- Ambient sounds.
- Birds and insects.
- Wind and vegetation movement.

Weather should initially be scripted and deterministic for gameplay testing.

---

# 3. PLAYER GAMEPLAY SYSTEMS

## 3.1 Third-person Character Controller

Required controls:

| Input | Action        |
| ----- | ------------- |
| W     | Move forward  |
| S     | Move backward |
| A     | Move left     |
| D     | Move right    |
| Shift | Sprint        |
| Space | Jump          |
| E     | Interact      |
| I     | Inventory     |
| M     | Map           |
| Tab   | Player status |
| Esc   | Pause menu    |

Movement:

- Walking.
- Running.
- Sprinting.
- Jumping.
- Climbing small obstacles.
- Interacting with objects.

Camera:

- Third-person follow camera.
- Mouse-controlled rotation.
- Adjustable camera distance.
- Camera collision handling.
- Smooth camera movement.

## 3.2 Player Status

Player has four primary survival statistics.

| Statistic | Function                   |
| --------- | -------------------------- |
| Health    | Overall physical condition |
| Energy    | Available physical stamina |
| Hydration | Water requirements         |
| Hunger    | Food requirements          |

All statistics should use values between 0 and 100.

Example:

- Sprinting reduces energy.
- Long hikes gradually increase hunger.
- Hot weather increases hydration consumption.
- Sleeping restores energy.
- Eating restores hunger.
- Drinking water restores hydration.

Avoid making survival too punishing. The game should remain an enjoyable adventure rather than a hardcore survival simulator.

## 3.3 Money System

Currency: LKR (Sri Lankan Rupees).

The player earns money through jobs.

Initial balance: Rs. 1,000.

Money is used for:

- Food.
- Water.
- Equipment.
- Transportation.
- Accommodation.
- Adventure expenses.

The game must maintain a transaction history.

Example:

| Transaction       | Amount |
| ----------------- | ------ |
| Initial balance   | +1,000 |
| Cafe job          | +1,500 |
| Food purchase     | -300   |
| Water purchase    | -150   |
| Backpack purchase | -2,500 |

All monetary calculations should use integer LKR values.

## 3.4 Part-time Job System

Jobs are an essential gameplay mechanic.

Initial jobs:

| Job                   | Reward    | Mini-game               |
| --------------------- | --------- | ----------------------- |
| Cafe Assistant        | Rs. 1,500 | Prepare orders          |
| Food Delivery         | Rs. 2,000 | Navigate delivery route |
| Shop Assistant        | Rs. 1,200 | Organize products       |
| Farm Helper           | Rs. 1,800 | Collect crops           |
| Hotel Helper          | Rs. 2,500 | Complete guest tasks    |
| Photography Assistant | Rs. 3,000 | Photograph objectives   |

Rewards are fictional game economy values, not real salary information.

Job mechanics:

- Jobs appear on a notice board or phone.
- Player accepts a job.
- Job objectives are displayed.
- Player completes the mini-game.
- Rewards are credited.
- Job completion is recorded.

Prevent repeatedly claiming rewards for the same completed job.

## 3.5 Shopping System

Create a shop where players can purchase equipment.

Initial equipment catalog:

| Item           | Price     |
| -------------- | --------- |
| Small Backpack | Rs. 2,500 |
| Hiking Shoes   | Rs. 4,000 |
| Water Bottle   | Rs. 500   |
| Flashlight     | Rs. 1,000 |
| Basic Tent     | Rs. 6,000 |
| Sleeping Bag   | Rs. 3,500 |
| Camera         | Rs. 8,000 |
| First Aid Kit  | Rs. 1,200 |
| Rain Jacket    | Rs. 2,500 |
| Hiking Pants   | Rs. 2,000 |

Equipment must have gameplay effects.

Examples:

- Hiking shoes improve movement on difficult trails.
- Better backpacks increase carrying capacity.
- Rain jackets reduce rain-related discomfort.
- Flashlights improve visibility at night.
- Cameras unlock photography missions.

## 3.6 Inventory System

The player has limited backpack capacity.

Inventory categories:

- Food.
- Water.
- Clothing.
- Hiking equipment.
- Camping equipment.
- Medical supplies.
- Photography equipment.

Requirements:

- Add items.
- Remove items.
- Equip items.
- Unequip items.
- Display item descriptions.
- Show item quantities.
- Calculate inventory weight.
- Prevent purchases beyond available money.
- Prevent carrying more than the backpack capacity.

## 3.7 Travel System

The player can travel between destinations.

Transportation options:

- Walking.
- Bus.
- Train.
- Tuk-tuk.
- Other unlocked transport options.

Each transport option has:

- Cost.
- Travel duration.
- Available destinations.
- Unlock requirements.

For the MVP, transport can use simplified fast-travel interactions with a cost and time progression. Full vehicle driving is outside the initial scope.

## 3.8 Hiking System

Hiking is the main adventure mechanic.

Trail features:

- Trail start and finish.
- Distance.
- Difficulty.
- Elevation changes.
- Checkpoints.
- Scenic viewpoints.
- Hidden discoveries.
- Water points.
- Campsites.

Trail difficulty:

| Difficulty | Gameplay                  |
| ---------- | ------------------------- |
| Easy       | Beginner-friendly         |
| Moderate   | Requires basic equipment  |
| Hard       | Requires good preparation |
| Extreme    | Advanced future content   |

Hiking mechanics:

- Walking and sprinting.
- Stamina consumption.
- Uphill movement.
- Slippery terrain.
- Trail navigation.
- Rest points.
- Collectible discoveries.

## 3.9 Camping System

Camping allows the player to recover after adventures.

Requirements:

- Place tent at designated camping areas.
- Sleep in tent.
- Restore energy.
- Progress time.
- Consume food and water.
- Save game at designated checkpoints.

Later enhancements:

- Campfire.
- Cooking.
- Camping equipment upgrades.
- Night photography.
- Weather-dependent camping.

## 3.10 Photography System

The player can use a camera to photograph locations.

Photography objectives:

- Photograph waterfalls.
- Photograph mountain viewpoints.
- Photograph wildlife.
- Photograph landscapes.
- Discover hidden viewpoints.

Rewards:

- Money.
- Experience.
- Achievement progress.
- Travel journal entries.

---

# 4. PROGRESSION SYSTEM

## 4.1 Player Experience

Players earn XP by:

- Completing jobs.
- Discovering destinations.
- Finishing hiking trails.
- Completing photography missions.
- Exploring hidden areas.

Example progression:

| Level | Unlock                 |
| ----- | ---------------------- |
| 1     | Village and basic jobs |
| 2     | Basic hiking equipment |
| 3     | First mountain trail   |
| 4     | Camping equipment      |
| 5     | Photography missions   |
| 6     | Advanced hiking trails |
| 7     | New travel region      |

## 4.2 Achievements

Examples:

- First Salary – Complete your first job.
- First Backpack – Purchase a backpack.
- First Adventure – Complete your first hiking trail.
- Mountain Explorer – Discover a mountain viewpoint.
- Happy Camper – Complete your first camping trip.
- Travel Photographer – Complete five photography objectives.
- Island Explorer – Unlock multiple regions.

---

# 5. USER INTERFACE

## 5.1 Main Menu

Options:

- New Game.
- Continue.
- Settings.
- Credits.
- Exit.

## 5.2 In-game HUD

Display:

- Health.
- Energy.
- Hunger.
- Hydration.
- Money.
- Current objective.
- Time.
- Interaction prompts.

## 5.3 Smartphone UI

The player has an in-game smartphone.

Applications:

**Map**

- Current position.
- Destinations.
- Hiking trails.
- Job locations.

**Jobs**

- Available jobs.
- Active jobs.
- Completed jobs.

**Wallet**

- Current balance.
- Income.
- Expenses.
- Transaction history.

**Travel Journal**

- Discovered locations.
- Photographs.
- Completed adventures.

**Inventory**

- Equipment.
- Consumables.
- Backpack capacity.

## 5.4 Shop UI

- Equipment categories.
- Item photographs or 3D previews.
- Prices.
- Item descriptions.
- Purchase button.
- Current wallet balance.

---

# 6. GAME SAVE SYSTEM

The game must save:

- Player position.
- Player statistics.
- Current money.
- Inventory.
- Equipped equipment.
- Completed jobs.
- Active missions.
- Discovered locations.
- Unlocked regions.
- Game time.
- Progression and achievements.

Use versioned JSON save files initially.

Include:

- Save.
- Load.
- New game.
- Save validation.
- Backup save.
- Corrupted save handling.

Do not store executable content in save files.

---

# 7. TECHNICAL ARCHITECTURE

## 7.1 Technology Stack

| Component       | Technology            |
| --------------- | --------------------- |
| Game engine     | Godot 4.x             |
| Programming     | GDScript              |
| 3D modelling    | Blender               |
| Textures        | CC0 / licensed assets |
| Audio           | Free licensed audio   |
| AI development  | Claude Code           |
| Version control | Git + GitHub          |
| Target build    | Windows 64-bit        |

## 7.2 Project Structure

```
trail-life/
│
├── project.godot
│
├── scenes/
│   ├── main/
│   │   ├── main_menu.tscn
│   │   └── game_world.tscn
│   │
│   ├── player/
│   │   ├── player.tscn
│   │   └── player_camera.tscn
│   │
│   ├── world/
│   │   ├── village.tscn
│   │   ├── hiking_trail.tscn
│   │   └── campsite.tscn
│   │
│   ├── jobs/
│   │   ├── cafe_job.tscn
│   │   └── delivery_job.tscn
│   │
│   ├── shops/
│   │   └── equipment_shop.tscn
│   │
│   └── ui/
│       ├── hud.tscn
│       ├── inventory.tscn
│       ├── smartphone.tscn
│       ├── map.tscn
│       └── pause_menu.tscn
│
├── scripts/
│   ├── player/
│   ├── systems/
│   │   ├── economy_manager.gd
│   │   ├── inventory_manager.gd
│   │   ├── survival_manager.gd
│   │   ├── job_manager.gd
│   │   ├── quest_manager.gd
│   │   ├── travel_manager.gd
│   │   ├── save_manager.gd
│   │   └── time_manager.gd
│   │
│   ├── interactions/
│   ├── jobs/
│   ├── items/
│   ├── world/
│   └── ui/
│
├── resources/
│   ├── items/
│   ├── jobs/
│   ├── missions/
│   ├── destinations/
│   └── trails/
│
├── assets/
│   ├── characters/
│   ├── environments/
│   ├── vegetation/
│   ├── props/
│   ├── equipment/
│   ├── textures/
│   ├── audio/
│   └── animations/
│
├── data/
│   └── game_config.json
│
├── tests/
│   ├── test_economy.gd
│   ├── test_inventory.gd
│   ├── test_survival.gd
│   └── test_progression.gd
│
└── docs/
    ├── GDD.md
    ├── ARCHITECTURE.md
    └── ASSET_LIST.md
```

## 7.3 Main Game Systems

Create independent managers using Godot Autoload singletons where appropriate.

| Manager          | Responsibility                    |
| ---------------- | --------------------------------- |
| GameManager      | Game state and progression        |
| EconomyManager   | Money and transactions            |
| InventoryManager | Items and equipment               |
| SurvivalManager  | Health, hunger, hydration, energy |
| JobManager       | Jobs and rewards                  |
| QuestManager     | Objectives and missions           |
| TravelManager    | Destinations and transportation   |
| TimeManager      | Day/night cycle                   |
| SaveManager      | Save and load                     |
| AudioManager     | Sound and music                   |

Avoid putting all logic inside the Player scene.

Use signals for communication between systems.

Example:

```
signal money_changed(new_balance: int)
signal job_completed(job_id: String)
signal item_purchased(item_id: String)
signal destination_discovered(destination_id: String)
```

## 7.4 Resource-based data design

Use custom Godot Resources for reusable data.

Examples:

- ItemData.
- JobData.
- TrailData.
- DestinationData.
- MissionData.

This makes content easier to add without rewriting game logic.

---

# 8. ASSET REQUIREMENTS

## 8.1 Character Assets

Required:

- One male low-poly character.
- Walking animation.
- Running animation.
- Jumping animation.
- Idle animation.
- Interaction animation.
- Backpack model.
- Basic clothing.

## 8.2 Environment Assets

Village:

- Houses.
- Roads.
- Cafe.
- Small grocery shop.
- Trees.
- Fences.
- Street lights.

Mountain:

- Terrain.
- Rocks.
- Grass.
- Trees.
- Tea plantations.
- Trails.
- Waterfalls.
- Rivers.
- Viewpoints.

Camping:

- Tent.
- Sleeping bag.
- Campfire.
- Camping table.
- Lantern.

## 8.3 Equipment Assets

- Backpack.
- Hiking shoes.
- Water bottle.
- Flashlight.
- Tent.
- Camera.
- First aid kit.
- Rain jacket.
- Food items.

## 8.4 Asset Sources

Use:

- Kenney – [https://kenney.nl/assets](https://kenney.nl/assets)
- Poly Haven – [https://polyhaven.com](https://polyhaven.com)
- Quaternius – [https://quaternius.com](https://quaternius.com)
- Sketchfab – [https://sketchfab.com](https://sketchfab.com)
- OpenGameArt – [https://opengameart.org](https://opengameart.org)

Check the license of every asset. Prefer CC0 or assets with clear commercial-use permissions.

Do not assume every downloadable model or sound is free for commercial redistribution.

---

# 9. PERFORMANCE REQUIREMENTS

The initial development target is a lightweight game that runs on modest Windows PCs.

Optimization:

- Low-poly models.
- Limited dynamic shadows.
- LOD for distant objects.
- Occlusion culling where appropriate.
- Texture size optimization.
- Scene chunking for future world expansion.
- Object pooling for repeated objects.
- Efficient terrain and vegetation rendering.

Target:

- 1280 × 720 minimum development resolution.
- 30 FPS baseline.
- 60 FPS stretch goal.

Keep the first playable region small and avoid huge open-world environments.

---

# 10. MVP SCOPE

Version 0.1 must include:

1. Third-person male character.
2. Character movement.
3. Camera control.
4. Small village.
5. One cafe.
6. One playable part-time job.
7. Money system.
8. Equipment shop.
9. Inventory.
10. One hiking trail.
11. Basic survival statistics.
12. One campsite.
13. Day/night cycle.
14. One completed adventure mission.
15. Save/load.

Out of scope for v0.1:

- Multiplayer.
- Online economy.
- Full Sri Lanka map.
- Complex vehicle driving.
- Real-world payments.
- Procedurally generated terrain.
- Advanced NPC AI.
- Fully dynamic weather simulation.

---

# 11. DEVELOPMENT ROADMAP

## Phase 1 – Foundation

- Install Godot.
- Create project.
- Configure input.
- Create project structure.
- Create player controller.

## Phase 2 – Character and World

- Third-person movement.
- Camera.
- Village environment.
- Interaction system.
- NPC placeholders.

## Phase 3 – Economy and Jobs

- Wallet.
- Transactions.
- Cafe mini-game.
- Job rewards.
- Shop.

## Phase 4 – Inventory

- Item resources.
- Backpack capacity.
- Equipment.
- Consumables.
- UI.

## Phase 5 – Hiking

- Trail environment.
- Stamina.
- Hunger.
- Hydration.
- Checkpoints.
- Exploration objectives.

## Phase 6 – Camping

- Tent interaction.
- Sleeping.
- Time progression.
- Survival recovery.

## Phase 7 – Polish

- Sound effects.
- Music.
- Animations.
- Lighting.
- UI improvements.

## Phase 8 – Release

- Testing.
- Bug fixing.
- Windows export.
- README.
- Demo video.

---

# 12. SUCCESS CRITERIA

The first playable build is successful when:

- The player can walk around the village.
- The player can enter a cafe job.
- The player can complete a mini-game.
- Money is correctly credited.
- The player can purchase equipment.
- Items appear in inventory.
- The player can start a hiking trail.
- Survival statistics respond to gameplay.
- The player can reach a campsite.
- The player can complete the adventure.
- Progress can be saved and restored.

**Final deliverable:** A playable Windows PC prototype demonstrating the complete Work → Earn → Shop → Travel → Hike → Camp gameplay loop.

---

# 13. FUTURE EXPANSION

After v0.1:

**Version 0.2**

- Ella region expansion.
- More jobs.
- More equipment.
- Photography missions.

**Version 0.3**

- Knuckles-inspired mountain region.
- Weather system.
- Advanced hiking mechanics.
- New camping equipment.

**Version 0.4**

- Public transportation.
- NPC interactions.
- Accommodation.
- Travel journal.

**Version 1.0**

- Multiple Sri Lankan regions.
- Expanded character customization.
- More jobs and activities.
- More hiking trails.
- Full adventure progression.