## Headless exercise of ShelterSim: runs a week of play and a week of neglect,
## printing summaries, and fails loudly if the core rules don't fire.
##   godot --path . --headless -s res://tools/sim_test.gd
extends SceneTree

func _init() -> void:
	var ok := true
	ok = _play_well() and ok
	ok = _neglect() and ok
	ok = _behaviour() and ok
	print("SIM TEST ", "PASSED" if ok else "FAILED")
	quit(0 if ok else 1)

func _check(cond: bool, what: String) -> bool:
	print(("  ok   " if cond else "  FAIL ") + what)
	return cond

func _run(sim: ShelterSim, hours: float, step := 0.25) -> void:
	var t := 0.0
	while t < hours:
		sim.tick(step)
		t += step

func _play_well() -> bool:
	print("--- a tended shelter ---")
	var sim := ShelterSim.new(1)
	var events := {}
	sim.event.connect(func(kind, _data): events[kind] = events.get(kind, 0) + 1)
	var ok := true
	# rescue a couple of cats and scavenge in parallel
	ok = _check(sim.send_rescue(0) == "", "rescuer 0 sent out") and ok
	ok = _check(sim.send_scavenge(1) == "", "rescuer 1 scavenging") and ok
	_run(sim, 8.0)
	ok = _check(sim.rescued_count == 1, "a cat came home (rescued=%d)" % sim.rescued_count) and ok
	ok = _check(sim.scrap > ShelterSim.START_SCRAP - 10, "scavenging paid (scrap=%d)" % sim.scrap) and ok
	# furnish the dorm
	var dorm := sim.room_at(Vector2i(1, 1))
	ok = _check(sim.buy_item("post", "basic", dorm) == "", "bought a post") and ok
	ok = _check(sim.buy_item("yarn", "basic", dorm) == "", "bought yarn") and ok
	ok = _check(sim.buy_item("bed", "luxury", dorm) != "", "luxury bed is locked without a workshop") and ok
	ok = _check(sim.rooms[dorm]["items"].size() == 5, "dorm holds 5 items") and ok
	ok = _check(sim.buy_item("mouse", "basic", dorm) == "", "6th item fits") and ok
	ok = _check(sim.buy_item("fish", "basic", dorm) == "room is full", "7th item is refused") and ok
	# build a kitchen in the shell
	ok = _check(sim.build_room(Vector2i(3, 1), "kitchen") == "", "kitchen ordered") and ok
	_run(sim, 12.0)
	ok = _check(sim.room_at(Vector2i(3, 1)) >= 0 and sim.rooms[sim.room_at(Vector2i(3, 1))]["kind"] == "kitchen", "kitchen built") and ok
	# care and observe, then a week
	sim.send_rescue(0)
	_run(sim, 8.0)
	sim.order_care(1, dorm)
	_run(sim, 2.0)
	var c := sim.living_cats()[0]
	sim.order_observe(1, c.id)
	for d in 7:
		if sim.people[0].idle():
			sim.order_care(0, dorm)
		_run(sim, 24.0)
		sim.buy_item("bowl", "basic", dorm)
	print(sim.summary())
	ok = _check(sim.deaths == 0, "nobody died in a tended shelter") and ok
	ok = _check(sim.happiness() > 45.0, "cats are doing alright (happiness %.0f)" % sim.happiness()) and ok
	ok = _check(sim.discoveries >= 1, "something was discovered (%d)" % sim.discoveries) and ok
	ok = _check(events.get("day", 0) >= 7, "days ticked over (%d)" % events.get("day", 0)) and ok
	return ok


func _neglect() -> bool:
	print("--- a neglected shelter ---")
	var sim := ShelterSim.new(2)
	var ok := true
	var dorm := sim.room_at(Vector2i(1, 1))
	# strip the dorm so nothing serves food or water
	for item in sim.rooms[dorm]["items"].duplicate():
		sim.sell_item(dorm, item)
	var c := sim.cats[0]
	_run(sim, 40.0)
	print(sim.summary())
	ok = _check(c.state == "depressed" or c.state == "dead", "neglect leads somewhere bad (state=%s)" % c.state) and ok
	_run(sim, 60.0)
	print(sim.summary())
	ok = _check(c.state == "dead", "starved cat dies within ~4 days (state=%s, cause=%s)" % [c.state, c.cause]) and ok
	ok = _check(sim.people[0].needs["morale"] < 60.0, "rescuers' morale took the hit (%.0f)" % sim.people[0].needs["morale"]) and ok
	# a sad-but-fed cat gets depressed, not dead
	var sim2 := ShelterSim.new(3)
	var d2 := sim2.room_at(Vector2i(1, 1))
	for item in sim2.rooms[d2]["items"].duplicate():
		if item["kind"] == "box":
			sim2.sell_item(d2, item)
	_run(sim2, 96.0)
	var c2 := sim2.cats[0]
	print(sim2.summary())
	ok = _check(c2.alive(), "a fed cat with nothing else stays alive") and ok
	ok = _check(c2.state == "depressed", "...but gets depressed (state=%s)" % c2.state) and ok
	return ok


## Cats actually move around, ask for cuddles, and get the zoomies.
func _behaviour() -> bool:
	print("--- behaviour ---")
	var sim := ShelterSim.new(4)
	var ok := true
	var dorm := sim.room_at(Vector2i(1, 1))
	sim.build_room(Vector2i(3, 1), "kitchen")
	_run(sim, 10.0)
	sim.buy_item("bowl", "basic", sim.room_at(Vector2i(3, 1)))
	sim.send_rescue(0)
	_run(sim, 8.0)
	var seen := {}
	var rooms_visited := {}
	var t := 0.0
	while t < 72.0:
		sim.tick(0.25)
		t += 0.25
		for c in sim.living_cats():
			seen[c.display_action()] = true
			rooms_visited[c.room] = true
	print("  actions seen: ", ", ".join(seen.keys()))
	ok = _check(seen.has("walk"), "cats walk") and ok
	ok = _check(seen.has("petme"), "cats ask to be petted") and ok
	ok = _check(seen.has("run") or seen.has("jump"), "cats run or jump") and ok
	ok = _check(rooms_visited.size() >= 2, "cats visit more than one room (%d)" % rooms_visited.size()) and ok
	ok = _check(sim.pet_cat(0, sim.cats[0].id) == "" or not sim.people[0].idle(), "Pet order is accepted") and ok
	return ok
