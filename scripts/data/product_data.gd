class_name ProductData
extends Resource
## One cafe product. Pure data: the job screen draws the icon from `shape`,
## `color` and `accent_color`, so a new product needs no new code.

## What the icon looks like. Each product has its own shape or colours.
enum Shape { CUP, TALL_GLASS, SQUARE, TRIANGLE, DIAMOND, CIRCLE }

@export var id: String = ""
@export var display_name: String = ""
@export var shape: Shape = Shape.CIRCLE
@export var color: Color = Color.WHITE
@export var accent_color: Color = Color.GRAY
