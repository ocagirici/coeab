extends Node2D
## Drop this scene into a Godot 4 project and press Play: a row of random cats,
## each cycling through every action, among a few world props. Click a cat to
## reroll it.

const ACTION_SECONDS := 2.6
const PIXEL_SCALE := 2.2

## kind, x and y as fractions of the viewport. Y is the ground line, so a prop
## lower on screen sorts in front of a cat above it and vice versa. The back row
## is the building site; the front row is the cats' own clutter.
const PROPS := [
	["tent", 0.08, 0.48], ["frame", 0.24, 0.47], ["fence", 0.39, 0.49],
	["workbench", 0.53, 0.48], ["sawhorse", 0.65, 0.50], ["logs", 0.75, 0.49],
	["stones", 0.84, 0.50], ["campfire", 0.93, 0.48],
	["plant", 0.03, 0.62], ["bed", 0.21, 0.72], ["wheelbarrow", 0.30, 0.75],
	["box", 0.40, 0.60], ["signpost", 0.47, 0.74], ["bricks", 0.57, 0.76],
	["post", 0.60, 0.59], ["barrel", 0.635, 0.60], ["anvil", 0.69, 0.73],
	["bowl", 0.79, 0.72], ["crate", 0.80, 0.58], ["fish", 0.84, 0.75],
	["toolbox", 0.91, 0.74], ["yarn", 0.95, 0.61], ["mouse", 0.97, 0.71],
]

var _cats: Array[Cat] = []
var _clock := 0.0
var _label: Label

func _ready() -> void:
	y_sort_enabled = true
	var size := get_viewport_rect().size
	for p in PROPS:
		var prop := Prop.new()
		prop.kind = p[0]
		prop.pixel_scale = PIXEL_SCALE
		prop.position = Vector2(size.x * p[1], size.y * p[2])
		add_child(prop)
	var count := 5
	for i in count:
		var cat := Cat.new()
		cat.cat_seed = randi()
		cat.pixel_scale = PIXEL_SCALE
		cat.position = Vector2(size.x * (float(i) + 0.5) / float(count), size.y * 0.66)
		cat.mood = CatEngine.MOODS[i % CatEngine.MOODS.size()]
		add_child(cat)
		_cats.append(cat)

	_label = Label.new()
	_label.position = Vector2(16, 12)
	add_child(_label)
	_advance(0)

func _process(delta: float) -> void:
	_clock += delta
	var step := int(_clock / ACTION_SECONDS)
	if step != int((_clock - delta) / ACTION_SECONDS):
		_advance(step)

func _advance(step: int) -> void:
	var action: String = CatEngine.ACTIONS[step % CatEngine.ACTIONS.size()]
	for cat in _cats:
		cat.play(action)
	if _label:
		_label.text = "%s   —   click a cat to reroll" % action

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		for cat in _cats:
			if cat.position.distance_to(event.position) < 70.0:
				print(cat.describe(), "  seed ", cat.randomize_cat())
