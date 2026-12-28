extends Node
## Developer tool: renders unlit quads and prints the pixel colours, to prove
## that vertex colours and material colours come out the same. Run windowed:
##   <godot> --path . res://tools/colour_check.tscn

const TARGET: Color = Color("#9A5B3C")


func _ready() -> void:
	await get_tree().process_frame
	var cases: Array[Dictionary] = []
	for hex: String in ["#9A5B3C", "#4A4A4E"]:
		var colour := Color(hex)
		cases.append({"name": "MeshKit quad (VillagePalette.solid_material, unshaded copy) " + hex,
				"mesh": _mesh_kit_quad(colour), "material": _unshaded_vertex_material(), "want": colour})
		cases.append({"name": "plain albedo " + hex, "mesh": _plain_quad(),
				"material": _albedo_material(colour), "want": colour})
		cases.append({"name": "raw sRGB vertex colour, no MeshKit " + hex,
				"mesh": _raw_vertex_quad(colour), "material": _unshaded_vertex_material(), "want": colour})
	for entry: Dictionary in cases:
		var got: Color = await _render(entry["mesh"], entry["material"])
		var want: Color = entry["want"]
		print("%-70s got #%s  want #%s" % [entry["name"], got.to_html(false), want.to_html(false)])
	get_tree().quit()


func _unshaded_vertex_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	return material


func _albedo_material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	return material


func _mesh_kit_quad(colour: Color) -> ArrayMesh:
	var kit := MeshKit.new()
	kit.quad(Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0),
			colour, Vector3(0, 0, 1))
	return _to_mesh(kit.vertices, kit.normals, kit.colors)


func _raw_vertex_quad(colour: Color) -> ArrayMesh:
	var kit := MeshKit.new()
	kit.quad(Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0),
			colour, Vector3(0, 0, 1))
	var colors := PackedColorArray()
	for _i: int in kit.vertices.size():
		colors.append(colour)
	return _to_mesh(kit.vertices, kit.normals, colors)


func _plain_quad() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.quad(Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0),
			Color.WHITE, Vector3(0, 0, 1))
	return _to_mesh(kit.vertices, kit.normals, kit.colors)


func _to_mesh(vertices: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _render(mesh: ArrayMesh, material: Material) -> Color:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(64, 64)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	viewport.add_child(camera)
	camera.position = Vector3(0, 0, 5)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	viewport.add_child(instance)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var colour: Color = viewport.get_texture().get_image().get_pixel(32, 32)
	viewport.queue_free()
	return colour
