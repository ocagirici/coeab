extends Node2D
## The shelter interior as a cutaway: a grid of Room tiles with cats living in
## them, Fallout Shelter style. Rooms draw in one layer, cats and props in a
## Y-sorted layer on top.

const PIXEL_SCALE := 1.6

## kind, column, row.
const LAYOUT := [
	["rock", 0, 0], ["rock", 1, 0], ["entrance", 2, 0], ["rock", 3, 0], ["rock", 4, 0],
	["dorm", 0, 1], ["kitchen", 1, 1], ["stairs", 2, 1], ["clinic", 3, 1], ["nursery", 4, 1],
	["workshop", 0, 2], ["stairs", 2, 2], ["storage", 3, 2], ["lounge", 4, 2],
	["power", 0, 3], ["water", 1, 3], ["stairs", 2, 3], ["garden", 3, 3], ["construction", 4, 3],
]
## room index in LAYOUT, u across the room, action, mood, seed, leg length (kittens are short).
const CATS := [
	[5, 0.72, "sleep", "sleepy", 20260812, 1.0], [6, 0.78, "eat", "happy", 7932, 1.0],
	[7, 0.30, "walk", "alert", 15851, 1.0], [8, 0.42, "sit", "calm", 23770, 1.0],
	[9, 0.30, "idle", "happy", 39608, 0.7], [9, 0.62, "petme", "happy", 4411, 0.7],
	[10, 0.36, "idle", "alert", 918, 1.0], [12, 0.48, "groom", "calm", 2718, 1.0],
	[13, 0.62, "stretch", "happy", 31337, 1.0], [16, 0.30, "scratch", "calm", 1234, 1.0],
	[2, 0.62, "sit", "alert", 5150, 1.0],
]

var _rooms: Array[Room] = []

func _ready() -> void:
	var rooms := Node2D.new()
	rooms.name = "Rooms"
	rooms.position = Vector2(64, 60)
	add_child(rooms)
	var actors := Node2D.new()
	actors.name = "Actors"
	actors.position = rooms.position
	actors.y_sort_enabled = true
	add_child(actors)
	for r in LAYOUT:
		var room := Room.new()
		room.kind = r[0]
		room.pixel_scale = PIXEL_SCALE
		room.cell = Vector2i(r[1], r[2])
		rooms.add_child(room)
		_rooms.append(room)
	for c in CATS:
		var room: Room = _rooms[c[0]]
		var cat := Cat.new()
		cat.cat_seed = c[4]
		cat.pixel_scale = PIXEL_SCALE
		cat.position = room.floor_position(c[1])
		cat.mood = c[3]
		cat.play(c[2])
		cat.leg_length = c[5]
		cat.facing_left = c[1] > 0.5
		actors.add_child(cat)
	var label := Label.new()
	label.position = Vector2(16, 12)
	label.text = "the shelter, cutaway   —   rooms snap to a %d x %d grid" % [int(Room.CELL_W_PX / 4), int(Room.CELL_H_PX / 4)]
	add_child(label)
