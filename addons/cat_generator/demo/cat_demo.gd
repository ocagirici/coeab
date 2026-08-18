extends Node2D
## Drop this scene into a Godot 4 project and press Play: a row of random cats,
## each cycling through every action. Click a cat to reroll it.

const ACTION_SECONDS := 2.6

var _cats: Array[Cat] = []
var _clock := 0.0
var _label: Label

func _ready() -> void:
	var size := get_viewport_rect().size
	var count := 5
	for i in count:
		var cat := Cat.new()
		cat.cat_seed = randi()
		cat.pixel_scale = 2.2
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
