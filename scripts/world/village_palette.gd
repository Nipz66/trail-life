class_name VillagePalette
extends RefCounted
## The one colour palette of the village (step 7). Every village mesh is
## coloured from these swatches through vertex colours, so the whole village
## shares a few materials. MeshKit stores vertex colours already converted to
## linear, so the materials do not convert them again. Shades (lighter or
## darker versions of a swatch) are allowed; new hues are not. Scenes that cannot call code (the counters, the
## sky) copy the hex values below; keep them in step.

## Village swatches. Order matches COLOURS.
enum Swatch {
	RED_EARTH, ROAD, GRASS, TEA, WALL_CREAM, WALL_TEAL, WALL_PINK,
	TIN_ROOF, TILE_ROOF, WOOD, TRIM_WHITE, SHADOW,
}

const COLOURS: Array[Color] = [
	Color("a5532f"),  # RED_EARTH: paths and terrace banks
	Color("4a4a4e"),  # ROAD: tarmac, ballast, rails
	Color("6e9a4b"),  # GRASS
	Color("2f6b3a"),  # TEA: tea bushes, dark foliage
	Color("e9d9a8"),  # WALL_CREAM
	Color("4f9c94"),  # WALL_TEAL
	Color("d98a8a"),  # WALL_PINK
	Color("8a7f78"),  # TIN_ROOF (grey-brown), stone
	Color("b5502c"),  # TILE_ROOF (terracotta), red cement floors
	Color("6b4630"),  # WOOD: doors, posts, trunks, counters
	Color("f2efe6"),  # TRIM_WHITE: window frames, posts, sign text
	Color("2b2622"),  # SHADOW: glass, openings, water tanks
]

## Sky and distance colours (not part of the village palette).
const SKY_TOP: Color = Color("6f9cc8")
const SKY_HORIZON: Color = Color("c9d6df")
const MIST: Color = Color("dde4e8")
const MOUNTAIN_NEAR: Color = Color("3f5f52")
const MOUNTAIN_MID: Color = Color("6c8494")
const MOUNTAIN_FAR: Color = Color("9bacba")

static var _materials: Dictionary = {}


static func colour(swatch: Swatch) -> Color:
	return COLOURS[swatch]


## A swatch made lighter (amount > 0) or darker (amount < 0), 0 to 1.
static func shade(swatch: Swatch, amount: float) -> Color:
	var base: Color = COLOURS[swatch]
	return base.lightened(amount) if amount >= 0.0 else base.darkened(-amount)


## Lit, vertex-coloured material shared by every village mesh.
static func solid_material() -> StandardMaterial3D:
	return _cached(&"solid", func() -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		return material)


## Unshaded, vertex-coloured material for the distant mountains. Fog still
## applies, so far layers fade into the mist.
static func distant_material() -> StandardMaterial3D:
	return _cached(&"distant", func() -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		return material)


## Unshaded, see-through material for the mist band (vertex alpha).
static func mist_material() -> StandardMaterial3D:
	return _cached(&"mist", func() -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		return material)


static func _cached(key: StringName, make: Callable) -> StandardMaterial3D:
	if not _materials.has(key):
		_materials[key] = make.call()
	return _materials[key]
