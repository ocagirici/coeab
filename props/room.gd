## A cutaway room tile for the shelter interior — Fallout Shelter style.
##
## Tiles live in res://art/rooms/ and are authored at PX_PER_UNIT pixels per cat
## unit, CELL_W_PX x CELL_H_PX per cell (a room can span several cells wide).
## Cats stand FLOOR_PX above the tile's bottom edge. A Room snaps itself to a
## grid: set `cell` (column, row) and it computes its own position.
##
##   var dorm := Room.new()
##   dorm.kind = "dorm"                 # res://art/rooms/dorm.svg
##   dorm.pixel_scale = 2.0             # same value as the cats inside it
##   dorm.cell = Vector2i(1, 2)         # second column, third row down
##   rooms.add_child(dorm)
##   cat.position = dorm.floor_position(0.5)   # stand mid-room
##
## Draw rooms in their own (non-Y-sorted) parent, then cats and props in a
## Y-sorted parent after it, and everything stacks the way a cutaway should.
class_name Room
extends Sprite2D

const PX_PER_UNIT := 4.0
const CELL_W_PX := 512.0
const CELL_H_PX := 320.0
const FLOOR_PX := 16.0
const DIR := "res://art/rooms/"

## Every tile in res://art/rooms/. `rock` is unexcavated earth, `construction`
## is a dug-out shell waiting to be furnished, `workshop` is two cells wide.
const KINDS := [
	"rock", "construction", "entrance", "stairs", "dorm", "kitchen", "workshop",
	"storage", "clinic", "nursery", "garden", "power", "water", "lounge",
]

## File name (without .svg) under res://art/rooms/.
@export var kind: String = "dorm":
	set(value):
		kind = value
		_apply()

## Pixels per cat unit — match the cats living in it.
@export var pixel_scale: float = 2.0:
	set(value):
		pixel_scale = value
		_apply()

## Grid slot: x = column, y = row (down). Position is derived from it.
@export var cell: Vector2i = Vector2i.ZERO:
	set(value):
		cell = value
		_apply()

func _ready() -> void:
	_apply()

func _apply() -> void:
	centered = false
	offset = Vector2.ZERO
	if kind != "":
		var path := DIR + kind + ".svg"
		if ResourceLoader.exists(path):
			texture = load(path)
		else:
			push_warning("Room: no such room '%s' (%s)" % [kind, path])
			texture = null
	var k := pixel_scale / PX_PER_UNIT
	scale = Vector2.ONE * k
	position = Vector2(cell.x * CELL_W_PX, cell.y * CELL_H_PX) * k

## On-screen size of one grid cell.
func cell_size() -> Vector2:
	return Vector2(CELL_W_PX, CELL_H_PX) * (pixel_scale / PX_PER_UNIT)

## How many grid columns this tile covers.
func width_cells() -> int:
	return roundi(texture.get_size().x / CELL_W_PX) if texture else 1

## A point on this room's floor, `u` = 0 at the left wall .. 1 at the right
## wall, in the parent's coordinates — hand it to a Cat's position.
func floor_position(u: float) -> Vector2:
	var k := pixel_scale / PX_PER_UNIT
	var w := texture.get_size().x if texture else CELL_W_PX
	return position + Vector2(w * u, CELL_H_PX - FLOOR_PX) * k
