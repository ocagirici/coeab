extends Node2D
## The playable shelter: ShelterSim drawn as a cutaway, with panels to rescue,
## scavenge, buy, build, care and observe.
##
## Mouse: click a room, a cat, or East / Bool to select. With a rescuer
## selected, right-click a room to send them there, a cat to go and pet it,
## or earth to dig it out. Wheel zooms toward the cursor, drag pans.
## Keys: space pauses, 1 / 2 / 3 set the speed, R sends a free rescuer out,
## + / - zoom, Home fits the whole base.

const PIXEL_SCALE := 1.25
## Cats, people and furniture relative to the rooms — Fallout Shelter keeps its
## people at about half the room height and the furniture in proportion.
const CAT_SCALE := 0.4
const PERSON_SCALE := 0.7
const ITEM_SCALE := 0.5
const PERSON_SPEED := 140.0            # layout px per second
const ORIGIN := Vector2(8, 40)
const PANEL_X := 816.0
const LOG_Y := 452.0
const HOURS_PER_SECOND := 0.1          # 1x: a game day in four real minutes
const SPEEDS := [0.0, 1.0, 3.0, 8.0]
const MIN_ZOOM := 1.0
const MAX_ZOOM := 3.0
const START_ZOOM := 1.6
const BAR_COLORS := {"ok": Color(0.31, 0.6, 0.35), "low": Color(0.94, 0.71, 0.29), "bad": Color(0.85, 0.15, 0.27)}
const HIGHLIGHT := Color(1, 0.85, 0.3, 0.9)

var sim: ShelterSim
var speed_index := 1
var selected_cat := -1
var selected_room := -1
var selected_person := -1
var camera: Camera2D
var _dirty := true
var _refresh_left := 0.0
var _toast_left := 0.0
var _press_pos := Vector2.ZERO
var _press_button := 0
var _dragging := false

var _rooms_layer: Node2D
var _items_layer: Node2D
var _actors_layer: Node2D
var _overlay: Node2D
var _room_nodes: Array[Room] = []
var _room_labels: Array[Label] = []
var _item_nodes: Dictionary = {}       # item id -> Prop
var _cat_nodes: Dictionary = {}        # cat id -> Cat
var _person_nodes: Array[Person] = []

var _hud: Label
var _speed_buttons: Array[Button] = []
var _people_box: VBoxContainer
var _people_widgets: Array = []
var _sel_box: VBoxContainer
var _sel_bars: Dictionary = {}
var _log: Label
var _toast: Label

func _ready() -> void:
	sim = ShelterSim.new(randi())
	sim.event.connect(_on_event)
	_rooms_layer = _layer("Rooms", false)
	_items_layer = _layer("Items", false)
	_actors_layer = _layer("Actors", true)
	_overlay = Node2D.new()
	_overlay.position = ORIGIN
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	for i in sim.rooms.size():
		var room := Room.new()
		room.pixel_scale = PIXEL_SCALE
		room.cell = sim.rooms[i]["cell"]
		room.kind = sim.rooms[i]["kind"]
		_rooms_layer.add_child(room)
		_room_nodes.append(room)
		var lab := Label.new()
		lab.position = room.position + Vector2(6, 4)
		lab.add_theme_font_size_override("font_size", 12)
		lab.add_theme_color_override("font_color", Color(1, 0.93, 0.7))
		_rooms_layer.add_child(lab)
		_room_labels.append(lab)
	for p in sim.people:
		var node := Person.new()
		node.kind = "east" if p.id == 0 else "bool"
		node.pixel_scale = PIXEL_SCALE * PERSON_SCALE
		node.facing_left = true
		_actors_layer.add_child(node)
		_person_nodes.append(node)
	camera = Camera2D.new()
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	add_child(camera)
	camera.make_current()
	_build_ui()
	view_fit_start()
	_sync()

func _layer(name_value: String, sorted: bool) -> Node2D:
	var n := Node2D.new()
	n.name = name_value
	n.position = ORIGIN
	n.y_sort_enabled = sorted
	add_child(n)
	return n

# ------------------------------------------------------------------ camera ----
## The base in world coordinates.
func world_rect() -> Rect2:
	var cell := Room.CELL_W_PX * PIXEL_SCALE / Room.PX_PER_UNIT
	var row := Room.CELL_H_PX * PIXEL_SCALE / Room.PX_PER_UNIT
	return Rect2(ORIGIN, Vector2(cell * ShelterSim.GRID_W, row * ShelterSim.GRID_H))

## The part of the screen the world shows through (the panels cover the rest).
func view_size() -> Vector2:
	return Vector2(PANEL_X, LOG_Y)

func world_point(screen: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen

func set_zoom(z: float, anchor_screen: Vector2) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	var under := camera.position + anchor_screen / camera.zoom.x
	camera.zoom = Vector2(z, z)
	camera.position = under - anchor_screen / z
	_clamp_camera()

func _clamp_camera() -> void:
	var view := view_size() / camera.zoom.x
	var pad := 24.0
	var lo := world_rect().position - Vector2(pad, pad)
	var hi := world_rect().end + Vector2(pad, pad) - view
	camera.position.x = (lo.x + hi.x) * 0.5 if hi.x < lo.x else clampf(camera.position.x, lo.x, hi.x)
	camera.position.y = (lo.y + hi.y) * 0.5 if hi.y < lo.y else clampf(camera.position.y, lo.y, hi.y)

## Start close on the entrance and the first rooms, like a vault door view.
func view_fit_start() -> void:
	camera.zoom = Vector2(START_ZOOM, START_ZOOM)
	var cell := world_rect().size / Vector2(ShelterSim.GRID_W, ShelterSim.GRID_H)
	var focus := ORIGIN + Vector2(cell.x * 2.5, cell.y * 1.25)     # the entrance and the first floor
	camera.position = focus - view_size() / START_ZOOM * 0.5
	_clamp_camera()

## Whole base at 1:1 — the layout the tests and screenshots assume.
func view_reset() -> void:
	camera.zoom = Vector2.ONE
	camera.position = Vector2.ZERO

# --------------------------------------------------------------- per frame ----
func _process(delta: float) -> void:
	var dt: float = delta * HOURS_PER_SECOND * SPEEDS[speed_index]
	if dt > 0.0:
		sim.tick(minf(dt, 0.5))
	_move_actors(delta)
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.4
		_sync()
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.text = ""

func _move_actors(delta: float) -> void:
	var k := minf(1.0, delta * 5.0)
	for c in sim.cats:
		if not _cat_nodes.has(c.id):
			continue
		var node: Cat = _cat_nodes[c.id]
		var target: Vector2
		if c.activity == "walk" and c.target_room >= 0:
			target = _along(_cat_path(c), c.progress())
			if absf(target.x - node.position.x) > 0.5:
				node.facing_left = target.x < node.position.x
		else:
			target = _room_nodes[c.room].floor_position(c.u)
		node.position = node.position.lerp(target, k) if node.position.distance_to(target) < 300.0 else target
	for p in sim.people:
		var node := _person_nodes[p.id]
		node.visible = not p.away and p.room >= 0
		if not node.visible:
			node.set_meta("snap", true)     # reappear where the sim says, no stroll from the door
		else:
			var target := _room_nodes[p.room].floor_position(p.u)
			if node.get_meta("snap", true):
				node.position = target
				node.set_meta("snap", false)
			var moving := node.position.distance_to(target) > 1.0
			if moving:
				node.facing_left = target.x < node.position.x
				node.position = node.position.move_toward(target, PERSON_SPEED * delta)
			node.state = "walk" if moving else _person_state(p)

func _person_state(p: PersonSim) -> String:
	if p.idle():
		return "idle"
	match p.job["kind"]:
		"build": return "work"
		"care", "pet": return "care"
		"observe": return "observe"
		"eat": return "eat"
		"sleep": return "sleep"
	return "idle"

## Waypoints for a walking cat: along the floor, and via the stairs column
## when it changes floors.
func _cat_path(c: CatSim) -> PackedVector2Array:
	var a := _room_nodes[c.room].floor_position(c.u)
	var b := _room_nodes[c.target_room].floor_position(c.target_u)
	var ra: Vector2i = sim.rooms[c.room]["cell"]
	var rb: Vector2i = sim.rooms[c.target_room]["cell"]
	if ra.y == rb.y:
		return PackedVector2Array([a, b])
	var stairs_a := sim.room_at(Vector2i(ShelterSim.ENTRANCE.x, ra.y))
	var stairs_b := sim.room_at(Vector2i(ShelterSim.ENTRANCE.x, rb.y))
	var sa := _room_nodes[stairs_a].floor_position(0.5)
	var sb := _room_nodes[stairs_b].floor_position(0.5)
	return PackedVector2Array([a, Vector2(sa.x, a.y), Vector2(sb.x, b.y), b])

func _along(path: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	var d := total * clampf(t, 0.0, 1.0)
	for i in range(1, path.size()):
		var seg := path[i - 1].distance_to(path[i])
		if d <= seg or i == path.size() - 1:
			return path[i - 1].lerp(path[i], 0.0 if seg == 0.0 else clampf(d / seg, 0.0, 1.0))
		d -= seg
	return path[path.size() - 1]

## Mirror the sim into nodes: rooms, items, cats, people, and the UI values.
func _sync() -> void:
	for i in sim.rooms.size():
		var r: Dictionary = sim.rooms[i]
		var node := _room_nodes[i]
		if r["kind"] == "gone":
			node.visible = false
		elif node.kind != r["kind"]:
			node.kind = r["kind"]
		var lab := _room_labels[i]
		if r["target"] != "" and r["progress"] > 0.0:
			lab.text = "%s %d%%" % ["digging" if r["target"] == "construction" else "building " + r["target"], int(r["progress"] * 100)]
		elif r["kind"] == "construction":
			lab.text = "empty shell — pick a room"
		else:
			lab.text = ""
	var live_items := {}
	for i in sim.rooms.size():
		for item in sim.rooms[i]["items"]:
			live_items[item["id"]] = item
			if not _item_nodes.has(item["id"]):
				var prop := Prop.new()
				prop.kind = item["kind"]
				prop.pixel_scale = PIXEL_SCALE * ITEM_SCALE
				_items_layer.add_child(prop)
				_item_nodes[item["id"]] = prop
			var node: Prop = _item_nodes[item["id"]]
			node.position = _room_nodes[i].floor_position(item["u"])
			node.modulate = Color.WHITE if item["tier"] == "basic" else (Color(1.0, 0.95, 0.8) if item["tier"] == "comfy" else Color(1.0, 0.9, 0.6))
	for id in _item_nodes.keys():
		if not live_items.has(id):
			_item_nodes[id].queue_free()
			_item_nodes.erase(id)
	for c in sim.cats:
		if not _cat_nodes.has(c.id):
			var cat := Cat.new()
			cat.cat_seed = c.cat_seed
			cat.pixel_scale = PIXEL_SCALE * CAT_SCALE * (0.8 if c.kitten else 1.0)
			cat.leg_length = 0.75 if c.kitten else 1.0
			cat.position = _room_nodes[c.room].floor_position(c.u)
			_actors_layer.add_child(cat)
			_cat_nodes[c.id] = cat
		var node: Cat = _cat_nodes[c.id]
		if not c.alive():
			node.visible = sim.day <= c.died_day
			node.modulate = Color(0.5, 0.5, 0.55, 0.8)
			node.play("sleep")
			continue
		node.set_mood(c.display_mood())
		node.play(c.display_action())
		node.eye_scale = 1.6 if c.needs["safety"] < 40.0 else 1.0
	_refresh_ui()
	_overlay.queue_redraw()

# ------------------------------------------------------------------- input ----
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE: _set_speed(0 if speed_index != 0 else 1)
			KEY_1: _set_speed(1)
			KEY_2: _set_speed(2)
			KEY_3: _set_speed(3)
			KEY_R: _try(sim.send_rescue(maxi(0, _free_person())))
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: set_zoom(camera.zoom.x * 1.25, view_size() * 0.5)
			KEY_MINUS, KEY_KP_SUBTRACT: set_zoom(camera.zoom.x / 1.25, view_size() * 0.5)
			KEY_HOME: set_zoom(MIN_ZOOM, view_size() * 0.5)
		return
	if event is InputEventMouseButton:
		var in_world: bool = event.position.x < PANEL_X and event.position.y < LOG_Y
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if in_world:
					set_zoom(camera.zoom.x * 1.15, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if in_world:
					set_zoom(camera.zoom.x / 1.15, event.position)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				if event.pressed:
					if in_world:
						_press_pos = event.position
						_press_button = event.button_index
						_dragging = false
				elif _press_button == event.button_index:
					if not _dragging and event.button_index == MOUSE_BUTTON_LEFT:
						select_at(world_point(event.position))
					_press_button = 0
					_dragging = false
			MOUSE_BUTTON_RIGHT:
				if event.pressed and in_world:
					command_at(world_point(event.position))
	elif event is InputEventMouseMotion and _press_button != 0:
		if not _dragging and event.position.distance_to(_press_pos) > 6.0:
			_dragging = true
		if _dragging:
			camera.position -= event.relative / camera.zoom.x
			_clamp_camera()

## Select the rescuer, cat or room under a point in world coordinates.
func select_at(point: Vector2) -> void:
	var local: Vector2 = point - ORIGIN
	var person := _person_at(local)
	if person >= 0:
		selected_person = person
		selected_cat = -1
		selected_room = sim.people[person].room
	else:
		var cat := _cat_at(local)
		if cat >= 0:
			selected_cat = cat
			selected_person = -1
			selected_room = sim.cat_by_id(cat).room
		else:
			var idx := _room_at_point(local)
			if idx >= 0:
				selected_room = idx
				selected_cat = -1
				selected_person = -1
	_dirty = true
	_sync()

## Right-click with a rescuer selected: go to a room, pet a cat, dig earth.
func command_at(point: Vector2) -> void:
	if selected_person < 0:
		_try("select East or Bool first (click them)")
		return
	var local: Vector2 = point - ORIGIN
	var cat := _cat_at(local)
	if cat >= 0:
		_try(sim.pet_cat(selected_person, cat))
		return
	var idx := _room_at_point(local)
	if idx < 0:
		return
	var kind: String = sim.rooms[idx]["kind"]
	if kind == "rock":
		_try(sim.dig(sim.rooms[idx]["cell"], selected_person))
	elif kind == "construction":
		selected_room = idx
		_try("pick a room for the shell in the panel")
	else:
		_try(sim.send_to(selected_person, idx))

func _person_at(local: Vector2) -> int:
	var h := 72.0 * PIXEL_SCALE * PERSON_SCALE
	for p in sim.people:
		var node := _person_nodes[p.id]
		if not node.visible:
			continue
		var d := local - node.position
		if absf(d.x) < 14.0 * PIXEL_SCALE and d.y < 4.0 and d.y > -h:
			return p.id
	return -1

func _cat_at(local: Vector2) -> int:
	var best := -1
	var best_d := 34.0 * PIXEL_SCALE * CAT_SCALE
	for c in sim.cats:
		if c.alive() and _cat_nodes.has(c.id):
			var d: float = (_cat_nodes[c.id].position + Vector2(0, -20 * PIXEL_SCALE * CAT_SCALE)).distance_to(local)
			if d < best_d:
				best_d = d
				best = c.id
	return best

func _room_at_point(local: Vector2) -> int:
	if local.x < 0 or local.y < 0:
		return -1
	var cell := Vector2i(int(local.x / (Room.CELL_W_PX * PIXEL_SCALE / 4.0)), int(local.y / (Room.CELL_H_PX * PIXEL_SCALE / 4.0)))
	return sim.room_at(cell)

## Run the world ahead without rendering (tools/shot.gd, tests).
func fast_forward(hours: float) -> void:
	var t := 0.0
	while t < hours:
		sim.tick(0.25)
		t += 0.25
	_dirty = true
	_sync()
	for c in sim.cats:
		if _cat_nodes.has(c.id):
			_cat_nodes[c.id].position = _room_nodes[c.room].floor_position(c.u)

## A day of sensible play, for screenshots: rescue, scavenge, furnish, observe.
func demo_state() -> void:
	sim.send_rescue(0)
	sim.send_scavenge(1)
	fast_forward(8.0)
	var dorm := sim.room_at(Vector2i(1, 1))
	sim.buy_item("post", "basic", dorm)
	sim.buy_item("yarn", "basic", dorm)
	sim.build_room(Vector2i(3, 1), "kitchen")
	sim.send_rescue(0)
	fast_forward(12.0)
	sim.buy_item("bowl", "basic", sim.room_at(Vector2i(3, 1)))
	if not sim.living_cats().is_empty():
		var c := sim.living_cats()[0]
		sim.order_observe(1, c.id)
		selected_cat = c.id
		selected_room = c.room
	fast_forward(10.0)
	_dirty = true
	_sync()

func _free_person() -> int:
	for p in sim.people:
		if p.idle():
			return p.id
	return -1

func _try(result: String) -> void:
	if result != "":
		_toast.text = result
		_toast_left = 3.0
	_dirty = true
	_sync()

func _set_speed(i: int) -> void:
	speed_index = i
	for b in _speed_buttons.size():
		_speed_buttons[b].button_pressed = b == i

func _on_event(kind: String, data: Dictionary) -> void:
	if kind in ["placed", "built", "rescued", "death"]:
		_dirty = true
	if kind == "rescued" and data.has("person"):
		_person_nodes[data["person"].id].carry(data["cat"].cat_seed)
	if kind == "death" and selected_cat == data["cat"].id:
		selected_cat = -1
		_dirty = true
	_log.text = "\n".join(sim.log.slice(maxi(0, sim.log.size() - 9)))

func _draw_overlay() -> void:
	var w := 3.0 / camera.zoom.x
	if selected_room >= 0:
		var node := _room_nodes[selected_room]
		var size := Vector2(node.texture.get_size().x, Room.CELL_H_PX) * (PIXEL_SCALE / Room.PX_PER_UNIT) if node.texture else node.cell_size()
		_overlay.draw_rect(Rect2(node.position, size), HIGHLIGHT, false, w)
	if selected_cat >= 0 and _cat_nodes.has(selected_cat):
		var p: Vector2 = _cat_nodes[selected_cat].position + Vector2(0, -22.0 * PIXEL_SCALE * CAT_SCALE)
		_overlay.draw_arc(p, 34.0 * PIXEL_SCALE * CAT_SCALE, 0, TAU, 40, HIGHLIGHT, w * 0.7)
	if selected_person >= 0:
		var node := _person_nodes[selected_person]
		if node.visible:
			var h := 72.0 * PIXEL_SCALE * PERSON_SCALE
			_overlay.draw_arc(node.position + Vector2(0, -h * 0.5), h * 0.6, 0, TAU, 48, HIGHLIGHT, w * 0.7)

# ---------------------------------------------------------------------- ui ----
func _build_ui() -> void:
	var ui := CanvasLayer.new()          # screen space: the camera never moves it
	ui.name = "UI"
	ui.layer = 1
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(PANEL_X, 0)
	panel.size = Vector2(1152 - PANEL_X, 648)
	panel.add_theme_stylebox_override("panel", _panel_style())
	ui.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.x = 1152 - PANEL_X - 12
	scroll.add_child(box)

	_hud = Label.new()
	_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hud)
	var speeds := HBoxContainer.new()
	box.add_child(speeds)
	for i in SPEEDS.size():
		var b := Button.new()
		b.text = ["❚❚", "1x", "3x", "8x"][i]
		b.toggle_mode = true
		b.button_pressed = i == speed_index
		b.pressed.connect(_set_speed.bind(i))
		speeds.add_child(b)
		_speed_buttons.append(b)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 12
	speeds.add_child(spacer)
	_button(speeds, "−", func(): set_zoom(camera.zoom.x / 1.25, view_size() * 0.5))
	_button(speeds, "+", func(): set_zoom(camera.zoom.x * 1.25, view_size() * 0.5))
	_button(speeds, "fit", func(): set_zoom(MIN_ZOOM, view_size() * 0.5))
	_toast = Label.new()
	_toast.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_toast)

	box.add_child(_header("Rescuers  —  click one, then right-click where to go"))
	_people_box = VBoxContainer.new()
	box.add_child(_people_box)
	for p in sim.people:
		var w := {}
		var name_button := Button.new()
		name_button.flat = true
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.pressed.connect(func():
			selected_person = p.id
			selected_cat = -1
			_try(""))
		_people_box.add_child(name_button)
		w["name"] = name_button
		w["bars"] = {}
		for n in Needs.PERSON:
			w["bars"][n] = _bar(_people_box, Needs.PERSON[n]["label"])
		var row := HBoxContainer.new()
		_people_box.add_child(row)
		w["rescue"] = _button(row, "Rescue", func(): _try(sim.send_rescue(p.id)))
		w["scavenge"] = _button(row, "Scavenge", func(): _try(sim.send_scavenge(p.id)))
		w["care"] = _button(row, "Care", func(): _try(sim.order_care(p.id, selected_room)))
		w["observe"] = _button(row, "Observe", func(): _try(sim.order_observe(p.id, selected_cat)))
		_people_widgets.append(w)

	box.add_child(_header("Selection"))
	_sel_box = VBoxContainer.new()
	box.add_child(_sel_box)

	var log_panel := PanelContainer.new()
	log_panel.position = Vector2(0, LOG_Y)
	log_panel.size = Vector2(PANEL_X, 648 - LOG_Y)
	log_panel.add_theme_stylebox_override("panel", _panel_style())
	ui.add_child(log_panel)
	_log = Label.new()
	_log.add_theme_font_size_override("font_size", 13)
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	log_panel.add_child(_log)
	_log.text = "\n".join(sim.log)

## Opaque panel background — the world scrolls underneath the UI now.
func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.095, 0.085)
	sb.border_color = Color(0.24, 0.21, 0.19)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	return sb

func _header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", HIGHLIGHT)
	return l

func _bar(parent: Control, label: String) -> Dictionary:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 84
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 100
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(150, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	return {"row": row, "bar": bar}

func _set_bar(w: Dictionary, value: float) -> void:
	var bar: ProgressBar = w["bar"]
	bar.value = value
	var sb := StyleBoxFlat.new()
	sb.bg_color = BAR_COLORS["ok"] if value > 50 else (BAR_COLORS["low"] if value > 25 else BAR_COLORS["bad"])
	bar.add_theme_stylebox_override("fill", sb)

func _button(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b

func _refresh_ui() -> void:
	_hud.text = "Day %d  %02d:%02d  %s\nScrap %d  ·  Cats %d  ·  Rescued %d\nDiscoveries %d  ·  Lost %d  ·  Happiness %.0f" % [
		sim.day, int(sim.hour), int(fmod(sim.hour, 1.0) * 60), "storm" if sim.weather == "storm" else "clear",
		sim.scrap, sim.living_cats().size(), sim.rescued_count, sim.discoveries, sim.deaths, sim.happiness()]
	for p in sim.people:
		var w: Dictionary = _people_widgets[p.id]
		w["name"].text = "%s%s — %s" % ["▶ " if selected_person == p.id else "", p.person_name, p.status()]
		for n in Needs.PERSON:
			_set_bar(w["bars"][n], p.needs[n])
		w["rescue"].disabled = not p.idle()
		w["scavenge"].disabled = not p.idle()
		w["care"].disabled = not p.idle() or selected_room < 0 or not sim.habitable(selected_room)
		w["observe"].disabled = not p.idle() or selected_cat < 0
	if _dirty:
		_dirty = false
		_rebuild_selection()
	elif selected_cat >= 0:
		var c := sim.cat_by_id(selected_cat)
		if c:
			for n in _sel_bars:
				_set_bar(_sel_bars[n], c.needs[n])

func _rebuild_selection() -> void:
	for child in _sel_box.get_children():
		child.queue_free()
	_sel_bars = {}
	var c := sim.cat_by_id(selected_cat) if selected_cat >= 0 else null
	if selected_person >= 0:
		_person_panel(sim.people[selected_person])
	elif c != null:
		_cat_panel(c)
	elif selected_room >= 0:
		_room_panel(selected_room)
	else:
		var l := Label.new()
		l.text = "Click a room, a cat, or a rescuer."
		_sel_box.add_child(l)

func _person_panel(p: PersonSim) -> void:
	var title := Label.new()
	title.text = "%s — %s" % [p.person_name, p.status()]
	_sel_box.add_child(title)
	var hint := Label.new()
	hint.text = "Right-click a room to walk there, a cat to go and pet it, or earth to dig it out. The buttons above still work too."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	_sel_box.add_child(hint)
	if selected_room >= 0 and sim.habitable(selected_room):
		var r: Dictionary = sim.rooms[selected_room]
		_button(_sel_box, "Go to the %s" % r["kind"], func(): _try(sim.send_to(p.id, selected_room)))

func _cat_panel(c: CatSim) -> void:
	var title := Label.new()
	title.text = "%s — %s %s\n%s, mood %.0f, health %.0f%s" % [c.cat_name, c.coat.to_lower(), "kitten" if c.kitten else "cat",
		c.state, c.mood, c.health, "  (being watched)" if c.observed_hours > 0.0 else ""]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_box.add_child(title)
	for n in Needs.CAT:
		_sel_bars[n] = _bar(_sel_box, Needs.CAT[n]["label"])
		_set_bar(_sel_bars[n], c.needs[n])
	var traits := Label.new()
	var lines := []
	for t in c.known:
		lines.append("%s %s" % [{"loves": "❤ loves", "hates": "✖ hates", "fears": "! afraid of"}[c.known[t]], Catalog.thing_label(t)])
	for i in c.unknown_count():
		lines.append("? unknown — watch what it does")
	traits.text = "\n".join(lines)
	traits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_box.add_child(traits)
	var row := HBoxContainer.new()
	_sel_box.add_child(row)
	_button(row, "Pet", func(): _try(sim.pet_cat(_free_person(), c.id)))
	_button(row, "Observe", func(): _try(sim.order_observe(_free_person(), c.id)))
	var hint := Label.new()
	hint.text = "Pet: a free rescuer goes over for a cuddle. Observe: sits with the cat for 6h and understands everything it reacts to."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	_sel_box.add_child(hint)

func _room_panel(idx: int) -> void:
	var r: Dictionary = sim.rooms[idx]
	var kind: String = r["kind"]
	var title := Label.new()
	title.text = "%s  (%d, %d)" % [kind, r["cell"].x, r["cell"].y]
	_sel_box.add_child(title)
	if kind == "rock":
		_button(_sel_box, "Dig out  (%d scrap, %dh)" % [Catalog.DIG_COST, int(Catalog.DIG_HOURS)], func(): _try(sim.dig(r["cell"])))
		return
	if kind == "construction":
		if r["target"] != "":
			return
		for rk in Catalog.ROOMS:
			var why := sim.room_locked(rk)
			var d: Dictionary = Catalog.ROOMS[rk]
			var b := _button(_sel_box, "%s  %d scrap, %dh%s%s" % [d["label"], d["cost"], d["hours"], "  (2 cells)" if d.get("cells", 1) == 2 else "", "  — " + why if why != "" else ""],
				func(): _try(sim.build_room(r["cell"], rk)))
			b.disabled = why != ""
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		return
	if not sim.habitable(idx):
		return
	var items: Array = r["items"]
	var il := Label.new()
	il.text = "Items %d / %d" % [items.size(), sim.slots(idx)]
	_sel_box.add_child(il)
	for item in items:
		var row := HBoxContainer.new()
		_sel_box.add_child(row)
		var l := Label.new()
		l.text = "%s %s" % [Catalog.TIERS[item["tier"]]["label"], Catalog.ITEMS[item["kind"]]["label"]]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 12)
		row.add_child(l)
		_button(row, "Sell", func(): sim.sell_item(idx, item); _try(""))
	_sel_box.add_child(_header("Shop — buy into this room"))
	for ik in Catalog.ITEMS:
		var d: Dictionary = Catalog.ITEMS[ik]
		var row := HBoxContainer.new()
		_sel_box.add_child(row)
		var l := Label.new()
		l.text = d["label"]
		l.custom_minimum_size.x = 110
		l.add_theme_font_size_override("font_size", 12)
		row.add_child(l)
		for tier in Catalog.TIER_ORDER:
			var why := sim.item_locked(ik, tier)
			var b := _button(row, "%s %d" % [Catalog.TIERS[tier]["label"].left(1), Catalog.item_cost(ik, tier)], func(): _try(sim.buy_item(ik, tier, idx)))
			b.disabled = why != ""
			b.tooltip_text = why if why != "" else "%s %s: %s" % [Catalog.TIERS[tier]["label"], d["label"], _serves_text(ik, tier)]
	var note := Label.new()
	note.text = "B / C / L = basic, comfy, luxury. Comfy and luxury are crafted in a workshop. Hover for what an item gives."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	_sel_box.add_child(note)

func _serves_text(kind: String, tier: String) -> String:
	var parts := []
	for n in Catalog.ITEMS[kind]["serves"]:
		parts.append("%s +%d" % [Needs.CAT[n]["label"].to_lower(), int(Catalog.item_serves(kind, tier, n))])
	return ", ".join(parts)
