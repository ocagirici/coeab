extends Node2D
## Every prop in Prop.KINDS laid out in rows with its name — a visual catalogue.
## Open res://props/prop_gallery.tscn and run the current scene (F6). Scroll with
## the mouse wheel or the arrow keys; buildings are on the last rows.

const PIXEL_SCALE := 2.2
const MARGIN := 28.0
const ROW_GAP := 40.0
const LABEL_H := 22.0

var _content_h := 0.0

func _unhandled_input(event: InputEvent) -> void:
	var step := 0.0
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step = 80.0
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step = -80.0
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_DOWN:
			step = 80.0
		elif event.keycode == KEY_UP:
			step = -80.0
	if step != 0.0:
		var limit := maxf(0.0, _content_h - get_viewport_rect().size.y)
		position.y = clampf(position.y - step, -limit, 0.0)

func _ready() -> void:
	var size := get_viewport_rect().size
	var x := MARGIN
	var y := MARGIN
	var row_h := 0.0
	var row: Array[Prop] = []
	for kind in Prop.KINDS:
		var prop := Prop.new()
		prop.kind = kind
		prop.pixel_scale = PIXEL_SCALE
		var w := maxf(prop.ground_width(), _label_width(kind)) + MARGIN
		if x + w > size.x - MARGIN and not row.is_empty():
			_place_row(row, y + row_h)
			y += row_h + LABEL_H + ROW_GAP
			x = MARGIN
			row_h = 0.0
			row = []
		prop.position.x = x + w * 0.5
		prop.set_meta("slot_w", w)
		row_h = maxf(row_h, prop.ground_height())
		row.append(prop)
		x += w
	_place_row(row, y + row_h)
	_content_h = y + row_h + LABEL_H + ROW_GAP

func _label_width(text: String) -> float:
	var font := ThemeDB.fallback_font
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, ThemeDB.fallback_font_size).x + 8.0

func _place_row(row: Array[Prop], ground_y: float) -> void:
	for prop in row:
		prop.position.y = ground_y
		add_child(prop)
		var label := Label.new()
		label.text = prop.kind
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = prop.get_meta("slot_w")
		label.position = Vector2(prop.position.x - label.custom_minimum_size.x * 0.5, ground_y + 10.0)
		label.add_theme_color_override("font_color", Color(0.72, 0.68, 0.62))
		add_child(label)
