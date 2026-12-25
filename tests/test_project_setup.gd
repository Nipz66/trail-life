extends "res://tests/base_test_case.gd"
## Sample test: checks the project settings that step 1 sets up.

const REQUIRED_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"jump", &"interact", &"inventory", &"pause",
	&"zoom_in", &"zoom_out",
]


func test_viewport_is_720p() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 1280)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 720)
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")


func test_uses_compatibility_renderer() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"),
			"gl_compatibility")


func test_input_actions_exist() -> void:
	for action: StringName in REQUIRED_ACTIONS:
		assert_true(InputMap.has_action(action), "Missing input action '%s'." % action)


func test_main_scene_loads() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	assert_true(ResourceLoader.exists(path), "Main scene '%s' not found." % path)
	assert_true(load(path) is PackedScene, "Main scene is not a PackedScene.")
