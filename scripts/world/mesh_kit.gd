class_name MeshKit
extends RefCounted
## Collects flat-shaded, vertex-coloured triangles and turns them into one
## ArrayMesh surface, so a whole building or the whole terrain is one draw
## call. Colours are given as palette (sRGB) colours and stored linear, which is
## what the materials expect in every renderer (the Compatibility renderer does
## not convert vertex colours itself). Every face takes an outward direction
## and is flipped when needed, so
## callers never have to think about winding order. The same triangles can be
## handed to a ConcavePolygonShape3D, so collision matches what is drawn.

var vertices: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var colors: PackedColorArray = PackedColorArray()


func triangle_count() -> int:
	return vertices.size() / 3


func is_empty() -> bool:
	return vertices.is_empty()


## One triangle. Its front faces `outward` (only the sign of the dot product
## matters, so a rough direction is enough).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	# Godot treats clockwise triangles as front faces; this is their normal.
	var normal: Vector3 = (c - a).cross(b - a)
	var length: float = normal.length()
	if length < 0.0000001:
		return
	normal /= length
	if normal.dot(outward) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		normal = -normal
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	var linear: Color = color.srgb_to_linear()
	for _i: int in 3:
		normals.append(normal)
		colors.append(linear)


## A flat four-sided face; a, b, c, d go around its edge in either direction.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
		outward: Vector3) -> void:
	tri(a, b, c, color, outward)
	tri(a, c, d, color, outward)


## A box of `size` centred on `xform`'s origin. The bottom face is left out by
## default (it sits on the ground and is never seen).
func box(xform: Transform3D, size: Vector3, color: Color, with_bottom: bool = false) -> void:
	var h: Vector3 = size * 0.5
	var p: Array[Vector3] = []
	for corner: Vector3 in [
			Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
			Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
			Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z),
			Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]:
		p.append(xform * corner)
	var b: Basis = xform.basis
	quad(p[4], p[5], p[6], p[7], color, b.y)
	if with_bottom:
		quad(p[0], p[1], p[2], p[3], color, -b.y)
	quad(p[0], p[1], p[5], p[4], color, -b.z)
	quad(p[3], p[2], p[6], p[7], color, b.z)
	quad(p[0], p[3], p[7], p[4], color, -b.x)
	quad(p[1], p[2], p[6], p[5], color, b.x)


## Axis-aligned box from its centre (the common case).
func block(center: Vector3, size: Vector3, color: Color) -> void:
	box(Transform3D(Basis.IDENTITY, center), size, color)


## A thin square beam from a to b (wires, frames, rails), with no end caps.
func beam(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var length: float = a.distance_to(b)
	if length < 0.0001:
		return
	var forward: Vector3 = (b - a) / length
	var up: Vector3 = Vector3.UP if absf(forward.y) < 0.95 else Vector3.RIGHT
	var side: Vector3 = forward.cross(up).normalized() * thickness * 0.5
	var lift: Vector3 = side.cross(forward).normalized() * thickness * 0.5
	var corners: Array[Vector3] = [side + lift, -side + lift, -side - lift, side - lift]
	for i: int in 4:
		var c0: Vector3 = corners[i]
		var c1: Vector3 = corners[(i + 1) % 4]
		quad(a + c0, b + c0, b + c1, a + c1, color, c0 + c1)


## A prism or frustum standing on `xform`'s origin: `sides` faces, bottom
## radius, top radius (0 makes a cone), height. Top cap included.
func column(xform: Transform3D, sides: int, bottom_radius: float, top_radius: float,
		height: float, color: Color, top_color: Color = color) -> void:
	var bottom: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i: int in sides:
		var angle: float = TAU * float(i) / float(sides)
		var dir: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		bottom.append(xform * (dir * bottom_radius))
		top.append(xform * (dir * top_radius + Vector3.UP * height))
	var apex: Vector3 = xform * (Vector3.UP * height)
	for i: int in sides:
		var j: int = (i + 1) % sides
		var mid_angle: float = TAU * (float(i) + 0.5) / float(sides)
		var out: Vector3 = xform.basis * Vector3(cos(mid_angle), 0.0, sin(mid_angle))
		if top_radius <= 0.0:
			tri(bottom[i], bottom[j], apex, color, out)
		else:
			quad(bottom[i], bottom[j], top[j], top[i], color, out)
			tri(top[i], top[j], apex, top_color, xform.basis.y)


## A low-poly ball (icosahedron, 20 faces) of radius 1 shaped by `xform`.
func ball(xform: Transform3D, color: Color, top_color: Color = color) -> void:
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var raw: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10),
		Vector3i(0, 10, 11), Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2),
		Vector3i(10, 7, 6), Vector3i(7, 1, 8), Vector3i(3, 9, 4), Vector3i(3, 4, 2),
		Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9), Vector3i(4, 9, 5),
		Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
	var p: Array[Vector3] = []
	for v: Vector3 in raw:
		p.append(xform * v.normalized())
	var center: Vector3 = xform.origin
	for f: Vector3i in faces:
		var face_center: Vector3 = (p[f.x] + p[f.y] + p[f.z]) / 3.0
		var shade_color: Color = top_color if face_center.y > center.y else color
		tri(p[f.x], p[f.y], p[f.z], shade_color, face_center - center)


## One mesh surface with the given material.
func commit(material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


## The triangles as a collision shape (exactly the drawn faces).
func to_concave_shape() -> ConcavePolygonShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(vertices)
	return shape
