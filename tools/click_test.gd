## Clicks on the game scene through the real input pipeline and checks that
## rooms, cats and rescuers get selected and right-click commands land —
## guards against a Control eating the clicks or a camera mapping mistake.
##   godot --path . -s res://tools/click_test.gd
extends SceneTree

func _init() -> void:
	var scene: Node = load("res://game/game.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.view_reset()
	await process_frame
	var ok := true
	var dorm: int = scene.sim.room_at(Vector2i(1, 1))
	var cell: Vector2 = scene._room_nodes[dorm].cell_size()
	# click the empty upper part of the dorm
	_click(scene.ORIGIN + Vector2(1.5 * cell.x, 1.2 * cell.y))
	await process_frame
	ok = _check(scene.selected_room == dorm and scene.selected_cat == -1, "room click selects the dorm (room=%d cat=%d)" % [scene.selected_room, scene.selected_cat]) and ok
	# click the cat
	var c: CatSim = scene.sim.cats[0]
	var cat_node: Cat = scene._cat_nodes[c.id]
	_click(scene.ORIGIN + cat_node.position + Vector2(0, -10))
	await process_frame
	ok = _check(scene.selected_cat == c.id, "cat click selects %s (cat=%d)" % [c.cat_name, scene.selected_cat]) and ok
	# click a rock cell
	_click(scene.ORIGIN + Vector2(0.5 * cell.x, 2.5 * cell.y))
	await process_frame
	var rock: int = scene.sim.room_at(Vector2i(0, 2))
	ok = _check(scene.selected_room == rock and scene.selected_cat == -1, "rock click selects rock (room=%d)" % scene.selected_room) and ok
	# click East (standing in the entrance), then right-click the dorm
	var east_node: Node2D = scene._person_nodes[0]
	_click(scene.ORIGIN + east_node.position + Vector2(0, -20))
	await process_frame
	ok = _check(scene.selected_person == 0, "rescuer click selects East (person=%d)" % scene.selected_person) and ok
	_click(scene.ORIGIN + Vector2(1.5 * cell.x, 1.2 * cell.y), MOUSE_BUTTON_RIGHT)
	await process_frame
	var east: PersonSim = scene.sim.people[0]
	ok = _check(not east.idle() and east.job["kind"] == "go" and east.room == dorm, "right-click sends East to the dorm (%s, room=%d)" % [east.status(), east.room]) and ok
	# zoom keeps the same world point under the cursor
	var anchor := Vector2(300, 200)
	var before: Vector2 = scene.world_point(anchor)
	scene.set_zoom(2.0, anchor)
	await process_frame
	var after: Vector2 = scene.world_point(anchor)
	ok = _check(before.distance_to(after) < 1.0, "zoom anchors on the cursor (%.1f px drift)" % before.distance_to(after)) and ok
	print("CLICK TEST ", "PASSED" if ok else "FAILED")
	quit(0 if ok else 1)

func _click(design_pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	# real clicks arrive in window pixels; Godot maps them back through the stretch
	var pos: Vector2 = root.get_final_transform() * design_pos
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)

func _check(cond: bool, what: String) -> bool:
	print(("  ok   " if cond else "  FAIL ") + what)
	return cond
