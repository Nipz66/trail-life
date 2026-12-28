# TRAIL LIFE

Third-person low-poly hiking and life sim set in a fictional region
inspired by Ella, Sri Lanka. Single-player, offline, Windows.

- Design: docs/GDD.md. Build v0.1 (section 10) only.
- Build steps: docs/PROMPTS.md. Do only the step I name.
- This file overrides docs/GDD.md when they disagree.

## Stack
- Godot 4.7.2, typed GDScript, Compatibility renderer
- Target: 720p, 30+ FPS on a Ryzen 5 7520U with integrated graphics
- No plugins without asking me
- Check the Godot 4.7 docs when unsure of an API. Never use Godot 3 syntax.

## Architecture
- One responsibility per Autoload manager; communicate with signals
- Create a manager only in the step that needs it. No empty stubs.
- Items, jobs and trails are custom Resources, not hardcoded values
- Money is an integer and changes only through EconomyManager
- Each stateful manager implements to_dict() and from_dict()
- Saves are versioned JSON, validated on load, with one backup
- No game logic in UI scripts

## v0.1 decisions
- The campsite rents tents for Rs. 500 per night, so buying is optional
- A rented tent works only at that campsite and never enters the inventory
- The rental ends when the player wakes; an active rental is saved
- If the player can't afford it, refuse with a clear message
- Sleeping restores energy to 70 in a rented tent, 100 in an owned tent
- Rental price, duration and energy values live in a Resource
- Save from the pause menu, plus an autosave after sleeping
- Sell only items whose effect works in v0.1
- Not in v0.1: XP and levels, achievements, smartphone, map screen,
  photography, weather, transport

## Tests
- Plain GDScript tests, no GUT
- Run them from a scene, so Autoloads are loaded:
  <godot> --headless --path . res://tests/test_runner.tscn
- The runner exits with code 0 on success and 1 on failure
- Cover economy, inventory, survival and save logic
- Tests must never touch the player's real save file

## Workflow
1. Build ONLY the step I ask for. List unrelated ideas; don't build them.
2. Give a short plan with the files you will change. Wait for my OK.
3. Use primitive meshes when an asset is missing.
4. Run the tests and the project, read the output and fix every error.
5. Finish with: files changed, what you ran, what I should test by hand,
   and known issues. Never say something works if you did not run it.
6. I measure FPS on my laptop. Put it on my test list whenever the 3D
   scene changes.
7. All remaining steps go on the branch step-3-save-load. I merge it into
   main after steps 5, 8 and 11. You never commit, push or switch branches.