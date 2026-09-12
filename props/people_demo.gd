extends Node2D
## East and Bool in every rig state, side by side — run the current scene (F6)
## to watch the animations. The last column carries a cat home.

const PIXEL_SCALE := 2.0

func _ready() -> void:
	var size := get_viewport_rect().size
	var states: Array = Person.STATES
	var col_w := size.x / states.size()
	for row in 2:
		var kind: String = ["east", "bool"][row]
		for i in states.size():
			var p := Person.new()
			p.kind = kind
			p.pixel_scale = PIXEL_SCALE
			p.position = Vector2(col_w * (i + 0.5), 260.0 + row * 300.0)
			p.facing_left = row == 1
			add_child(p)
			if states[i] == "carry":
				p.carry(20260812 + row)
				p.set_meta("recarry", true)
			else:
				p.state = states[i]
			if row == 0:
				var label := Label.new()
				label.text = states[i]
				label.position = Vector2(col_w * i, 24.0)
				label.custom_minimum_size.x = col_w
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				label.add_theme_color_override("font_color", Color(0.72, 0.68, 0.62))
				add_child(label)

func _process(_delta: float) -> void:
	for child in get_children():
		if child is Person and child.has_meta("recarry") and not child.carrying():
			child.carry(20260812)
