## Clicks on the game scene through the real input pipeline and checks that
## rooms and cats get selected — guards against a Control eating the clicks.
##   godot --path . -s res://tools/click_test.gd
extends SceneTree

func _init() -> void:
	var scene: Node = load("res://game/game.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var ok := true
	var dorm: int = scene.sim.room_at(Vector2i(1, 1))
	var cell: Vector2 = scene._room_nodes[dorm].cell_size()
	# click the empty upper part of the dorm
	ok = _click(scene, scene.ORIGIN + Vector2(1.5 * cell.x, 1.2 * cell.y)) and ok
	await process_frame
	ok = _check(scene.selected_room == dorm and scene.selected_cat == -1, "room click selects the dorm (room=%d cat=%d)" % [scene.selected_room, scene.selected_cat]) and ok
	# click the cat
	var c: CatSim = scene.sim.cats[0]
	var cat_node: Cat = scene._cat_nodes[c.id]
	ok = _click(scene, scene.ORIGIN + cat_node.position + Vector2(0, -10)) and ok
	await process_frame
	ok = _check(scene.selected_cat == c.id, "cat click selects %s (cat=%d)" % [c.cat_name, scene.selected_cat]) and ok
	# click a rock cell
	ok = _click(scene, scene.ORIGIN + Vector2(0.5 * cell.x, 2.5 * cell.y)) and ok
	await process_frame
	var rock: int = scene.sim.room_at(Vector2i(0, 2))
	ok = _check(scene.selected_room == rock and scene.selected_cat == -1, "rock click selects rock (room=%d)" % scene.selected_room) and ok
	print("CLICK TEST ", "PASSED" if ok else "FAILED")
	quit(0 if ok else 1)

func _click(scene: Node, design_pos: Vector2) -> bool:
	# real clicks arrive in window pixels; Godot maps them back through the stretch
	var pos: Vector2 = root.get_final_transform() * design_pos
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	Input.parse_input_event(up)
	return true

func _check(cond: bool, what: String) -> bool:
	print(("  ok   " if cond else "  FAIL ") + what)
	return cond
