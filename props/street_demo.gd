extends Node2D
## A street after the disaster: the rescuers' shelter, four wrecked buildings,
## debris, and cats hiding around it all. Press R to rebuild everything, and
## again to wreck it — that's Prop.repair() / Prop.ruin() swapping kinds in place.

const PIXEL_SCALE := 2.2
const GROUND := 0.86

## kind, x as a fraction of the viewport. All on the GROUND line.
const BUILDINGS := [
	["shelter", 0.10], ["house_ruined", 0.29], ["shop_ruined", 0.48],
	["flats_ruined", 0.66], ["barn_ruined", 0.86],
]
## kind, x, y — debris and salvage in front of the buildings.
const CLUTTER := [
	["bricks", 0.05, 0.95], ["planks", 0.16, 0.92], ["logs", 0.22, 0.95],
	["rubble", 0.40, 0.93], ["car_wrecked", 0.58, 0.95], ["wheelbarrow", 0.75, 0.93],
	["toolbox", 0.90, 0.96],
]
## x, y, action, mood, seed — cats hiding in the wreckage.
const CATS := [
	[0.20, 0.93, "sit", "calm", 20260812], [0.46, 0.96, "sleep", "sleepy", 7932],
	[0.62, 0.90, "idle", "afraid", 15851], [0.82, 0.95, "groom", "calm", 23770],
	[0.94, 0.92, "idle", "alert", 39608],
]

var _buildings: Array[Prop] = []
var _repaired := false
var _label: Label

func _ready() -> void:
	y_sort_enabled = true
	var size := get_viewport_rect().size
	for b in BUILDINGS:
		var prop := Prop.new()
		prop.kind = b[0]
		prop.pixel_scale = PIXEL_SCALE
		prop.position = Vector2(size.x * b[1], size.y * GROUND)
		add_child(prop)
		_buildings.append(prop)
	for c in CLUTTER:
		var prop := Prop.new()
		prop.kind = c[0]
		prop.pixel_scale = PIXEL_SCALE
		prop.position = Vector2(size.x * c[1], size.y * c[2])
		add_child(prop)
	for c in CATS:
		var cat := Cat.new()
		cat.cat_seed = c[4]
		cat.pixel_scale = PIXEL_SCALE
		cat.position = Vector2(size.x * c[0], size.y * c[1])
		cat.mood = c[3]
		cat.play(c[2])
		cat.facing_left = c[0] > 0.5
		add_child(cat)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	add_child(_label)
	_apply_repaired()

## Rebuild (true) or wreck (false) every building that has a twin. Safe to call
## before the scene is ready — the state is applied once it is.
func set_repaired(value: bool) -> void:
	_repaired = value
	if is_node_ready():
		_apply_repaired()

func _apply_repaired() -> void:
	for b in _buildings:
		if _repaired:
			b.repair()
		else:
			b.ruin()
	_update_label()

func _update_label() -> void:
	if _label:
		_label.text = ("rebuilt" if _repaired else "after the disaster") + "   —   R to " + ("wreck" if _repaired else "rebuild")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		set_repaired(not _repaired)
