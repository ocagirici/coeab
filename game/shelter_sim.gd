## The world model: clock, scrap, rooms on a grid, placed items, cats and the
## two rescuers. No scene tree — tick it from a scene, or from a headless test.
##
## The loop: rescuers bring cats home from the ruins, cats use items to keep
## their needs up, unmet needs make them depressed (mood needs) or kill them
## (food, water), scrap buys items and rooms, and watching cats reveals what
## each one loves, hates and fears. Everything the UI shows comes from here.
class_name ShelterSim
extends RefCounted

## kind: "log" (text), "discovery", "death", "depressed", "recovered", "rescued",
## "built", "placed", "storm", "day". data always has "text".
signal event(kind: String, data: Dictionary)

const GRID_W := 5
const GRID_H := 4
const ENTRANCE := Vector2i(2, 0)
const PERSON_NAMES := ["East", "Bool"]
const START_SCRAP := 90
const RESCUE_HOURS := 4.0
const SCAVENGE_HOURS := 4.0
const CARE_HOURS := 1.0
const OBSERVE_HOURS := 6.0

var hour := 8.0
var day := 1
var scrap := START_SCRAP
var weather := "clear"           # clear | storm
var storm_left := 0.0
## {kind, cell: Vector2i, cells: int, items: Array[Dictionary], progress: float, target: String}
var rooms: Array[Dictionary] = []
var cats: Array[CatSim] = []
var people: Array[PersonSim] = []
var rescued_count := 0
var discoveries := 0
var deaths := 0
var log: Array[String] = []
var rng := RandomNumberGenerator.new()
var _next_cat_id := 1
var _next_item_id := 1

func _init(seed_value := 20260912) -> void:
	rng.seed = seed_value
	for y in GRID_H:
		for x in GRID_W:
			rooms.append({"kind": "rock", "cell": Vector2i(x, y), "cells": 1, "items": [], "progress": 0.0, "target": ""})
	_set_room(ENTRANCE, "entrance")
	for y in range(1, GRID_H):
		_set_room(Vector2i(ENTRANCE.x, y), "stairs")
	_set_room(Vector2i(1, 1), "dorm")
	_set_room(Vector2i(3, 1), "construction")
	for i in PERSON_NAMES.size():
		var p := PersonSim.new(i, PERSON_NAMES[i])
		p.room = room_at(ENTRANCE)
		people.append(p)
	var dorm := room_at(Vector2i(1, 1))
	_place(dorm, "bowl", "basic")
	_place(dorm, "bucket", "basic")
	_place(dorm, "box", "basic")
	_add_cat(dorm)
	_say("log", "Day 1. Two rescuers, one dormitory, one cat. The town is full of cats that need you.")

# ------------------------------------------------------------------ rooms ----
func room_at(cell: Vector2i) -> int:
	for i in rooms.size():
		var r := rooms[i]
		if r["cell"].y == cell.y and cell.x >= r["cell"].x and cell.x < r["cell"].x + r["cells"]:
			return i
	return -1

func room_has(kind: String) -> bool:
	for r in rooms:
		if r["kind"] == kind:
			return true
	return false

func _set_room(cell: Vector2i, kind: String) -> void:
	var i := room_at(cell)
	rooms[i]["kind"] = kind
	rooms[i]["progress"] = 0.0
	rooms[i]["target"] = ""

func slots(room_idx: int) -> int:
	return Catalog.SLOTS_PER_CELL * int(rooms[room_idx]["cells"])

func room_bonus(room_idx: int, need: String) -> float:
	var kind: String = rooms[room_idx]["kind"]
	if Catalog.ROOMS.has(kind):
		return float(Catalog.ROOMS[kind]["bonus"].get(need, 1.0))
	return 1.0

## Rooms cats can live in (not rock, stairs, construction).
func habitable(room_idx: int) -> bool:
	return rooms[room_idx]["kind"] not in ["rock", "stairs", "construction"]

# ------------------------------------------------------------ unlock/buy ----
## "" when allowed, otherwise the reason it is locked.
func item_locked(kind: String, tier: String) -> String:
	var rule: Dictionary = Catalog.ITEMS[kind]["unlock"]
	if rescued_count < rule.get("rescued", 0):
		return "rescue %d cats" % rule["rescued"]
	if discoveries < rule.get("discoveries", 0):
		return "discover %d traits" % rule["discoveries"]
	var t: Dictionary = Catalog.TIERS[tier]
	if t["needs_room"] != "" and not room_has(t["needs_room"]):
		return "needs a %s" % t["needs_room"]
	if rescued_count < t["rescued"]:
		return "rescue %d cats" % t["rescued"]
	return ""

func room_locked(kind: String) -> String:
	var rule: Dictionary = Catalog.ROOMS[kind]["unlock"]
	if rescued_count < rule.get("rescued", 0):
		return "rescue %d cats" % rule["rescued"]
	return ""

## Buy an item straight into a room. Returns "" or the reason it failed.
func buy_item(kind: String, tier: String, room_idx: int) -> String:
	if not Catalog.ITEMS.has(kind) or not Catalog.TIERS.has(tier):
		return "no such item"
	var why := item_locked(kind, tier)
	if why != "":
		return "locked: " + why
	if room_idx < 0 or not habitable(room_idx):
		return "pick a room first"
	if rooms[room_idx]["items"].size() >= slots(room_idx):
		return "room is full"
	var cost := Catalog.item_cost(kind, tier)
	if scrap < cost:
		return "need %d scrap" % cost
	scrap -= cost
	var item := _place(room_idx, kind, tier)
	_say("placed", "%s %s placed in the %s." % [Catalog.TIERS[tier]["label"], Catalog.ITEMS[kind]["label"].to_lower(), rooms[room_idx]["kind"]], {"item": item})
	_experience_room(room_idx, kind)
	return ""

## Sell an item back for half price.
func sell_item(room_idx: int, item: Dictionary) -> void:
	var items: Array = rooms[room_idx]["items"]
	if item in items:
		items.erase(item)
		scrap += int(Catalog.item_cost(item["kind"], item["tier"]) / 2)
		for c in cats:
			if c.activity_item == item or c.pending_item == item:
				_release(c)
				c.activity = ""

func _place(room_idx: int, kind: String, tier: String) -> Dictionary:
	var items: Array = rooms[room_idx]["items"]
	var item := {"id": _next_item_id, "kind": kind, "tier": tier, "room": room_idx, "u": 0.0, "busy": -1}
	_next_item_id += 1
	items.append(item)
	_relayout(room_idx)
	return item

func _relayout(room_idx: int) -> void:
	var items: Array = rooms[room_idx]["items"]
	var n := items.size()
	for i in n:
		items[i]["u"] = (float(i) + 0.5) / float(maxi(n, 2)) * 0.8 + 0.1

# ------------------------------------------------------------------ build ----
## Start digging out a rock cell. Needs an idle rescuer.
func dig(cell: Vector2i, person_idx := -1) -> String:
	var i := room_at(cell)
	if i < 0 or rooms[i]["kind"] != "rock":
		return "not rock"
	if cell.y == 0:
		return "too close to the surface"
	if scrap < Catalog.DIG_COST:
		return "need %d scrap" % Catalog.DIG_COST
	var p := _pick_person(person_idx)
	if p == null:
		return "both rescuers are busy" if person_idx < 0 else "%s is busy" % people[person_idx].person_name
	scrap -= Catalog.DIG_COST
	rooms[i]["target"] = "construction"
	_start_job(p, {"kind": "build", "hours_left": Catalog.DIG_HOURS, "hours_total": Catalog.DIG_HOURS, "room": i, "text": "digging"})
	p.room = i
	return ""

## Turn a construction shell (or a rock cell next to one, for two-cell rooms) into a room.
func build_room(cell: Vector2i, kind: String, person_idx := -1) -> String:
	if not Catalog.ROOMS.has(kind):
		return "no such room"
	var why := room_locked(kind)
	if why != "":
		return "locked: " + why
	var i := room_at(cell)
	if i < 0 or rooms[i]["kind"] != "construction":
		return "dig it out first"
	var cells := Catalog.room_cells(kind)
	if cells == 2:
		var j := room_at(cell + Vector2i(1, 0))
		if j < 0 or rooms[j]["kind"] not in ["construction", "rock"] or rooms[j]["cells"] != 1:
			return "needs a free cell to its right"
	var cost: int = Catalog.ROOMS[kind]["cost"]
	if scrap < cost:
		return "need %d scrap" % cost
	var p := _pick_person(person_idx)
	if p == null:
		return "both rescuers are busy" if person_idx < 0 else "%s is busy" % people[person_idx].person_name
	scrap -= cost
	rooms[i]["target"] = kind
	var hours: float = Catalog.ROOMS[kind]["hours"]
	_start_job(p, {"kind": "build", "hours_left": hours, "hours_total": hours, "room": i, "text": "building a " + kind})
	p.room = i
	return ""

func _finish_build(i: int) -> void:
	var target: String = rooms[i]["target"]
	if target == "":
		return
	if Catalog.room_cells(target) == 2:
		var j := room_at(rooms[i]["cell"] + Vector2i(1, 0))
		rooms[j]["kind"] = "gone"          # merged into the two-cell room
		rooms[j]["cells"] = 0
		rooms[i]["cells"] = 2
	rooms[i]["kind"] = target
	rooms[i]["target"] = ""
	rooms[i]["progress"] = 0.0
	_say("built", "The %s is finished." % target, {"room": i})
	for p in people:
		p.cheer(4.0)

# --------------------------------------------------------------- rescuers ----
## A specific rescuer if asked for (and free), otherwise whoever is free.
func _pick_person(person_idx: int) -> PersonSim:
	if person_idx >= 0 and person_idx < people.size():
		return people[person_idx] if people[person_idx].idle() else null
	return _idle_person()

## Walk a rescuer to a room and wait there. Right-click in the game.
func send_to(person_idx: int, room_idx: int) -> String:
	if person_idx < 0 or person_idx >= people.size():
		return "select East or Bool first"
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	if room_idx < 0 or not habitable(room_idx):
		return "nowhere to stand there"
	var ca: Vector2i = rooms[p.room]["cell"] if p.room >= 0 else ENTRANCE
	var cb: Vector2i = rooms[room_idx]["cell"]
	var t := 0.1 + 0.15 * (absi(ca.x - cb.x) + absi(ca.y - cb.y))
	p.room = room_idx
	p.u = p.home_u
	_start_job(p, {"kind": "go", "hours_left": t, "hours_total": t, "text": "walking"})
	return ""

func _idle_person() -> PersonSim:
	for p in people:
		if p.idle():
			return p
	return null

func _start_job(p: PersonSim, job: Dictionary) -> void:
	p.job = job

func send_rescue(person_idx: int) -> String:
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	if p.needs["energy"] < 25.0:
		return "%s is too tired" % p.person_name
	if _free_beds() <= 0:
		return "no habitable room has space"
	p.away = true
	p.room = -1
	_start_job(p, {"kind": "rescue", "hours_left": RESCUE_HOURS, "hours_total": RESCUE_HOURS, "text": "out rescuing"})
	_say("log", "%s heads into the ruins to look for a cat." % p.person_name)
	return ""

func send_scavenge(person_idx: int) -> String:
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	if p.needs["energy"] < 20.0:
		return "%s is too tired" % p.person_name
	p.away = true
	p.room = -1
	_start_job(p, {"kind": "scavenge", "hours_left": SCAVENGE_HOURS, "hours_total": SCAVENGE_HOURS, "text": "scavenging"})
	return ""

## Pet and tidy up after every cat in a room.
func order_care(person_idx: int, room_idx: int) -> String:
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	if room_idx < 0 or not habitable(room_idx):
		return "pick a room first"
	p.room = room_idx
	p.u = p.home_u
	_start_job(p, {"kind": "care", "hours_left": CARE_HOURS, "hours_total": CARE_HOURS, "room": room_idx, "text": "caring"})
	for c in cats:
		if c.alive() and c.room == room_idx and c.activity in ["", "walk"]:
			_release(c)
			_walk(c, room_idx, clampf(p.u - 0.1, 0.1, 0.9))
			c.pending_need = "affection"
	return ""

## One rescuer goes and pets one cat, wherever it is. Quick, and the cat loves it.
func pet_cat(person_idx: int, cat_id: int) -> String:
	if person_idx < 0 or person_idx >= people.size():
		return "nobody is free"
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	var c := cat_by_id(cat_id)
	if c == null or not c.alive():
		return "no such cat"
	if c.activity == "walk":
		c.room = c.target_room
		c.u = c.target_u
	_release(c)
	p.room = c.room
	p.u = clampf(c.u + 0.12, 0.1, 0.95)
	c.activity = "affection"
	c.activity_total = 0.3
	c.activity_left = 0.3
	_start_job(p, {"kind": "pet", "hours_left": 0.3, "hours_total": 0.3, "cat": cat_id, "text": "petting " + c.cat_name})
	return ""

## Sit with one cat for a while: anything it experiences meanwhile is understood.
func order_observe(person_idx: int, cat_id: int) -> String:
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	var c := cat_by_id(cat_id)
	if c == null or not c.alive():
		return "no such cat"
	c.observed_hours = OBSERVE_HOURS
	p.room = c.room
	_start_job(p, {"kind": "observe", "hours_left": OBSERVE_HOURS, "hours_total": OBSERVE_HOURS, "cat": cat_id, "text": "watching " + c.cat_name})
	return ""

func order_rest(person_idx: int, what: String) -> String:
	var p := people[person_idx]
	if not p.idle():
		return "%s is busy" % p.person_name
	if what == "eat":
		_start_job(p, {"kind": "eat", "hours_left": 0.5, "hours_total": 0.5, "text": "eating"})
	else:
		_start_job(p, {"kind": "sleep", "hours_left": 6.0, "hours_total": 6.0, "text": "sleeping"})
	return ""

func _finish_job(p: PersonSim) -> void:
	var job := p.job
	p.job = {}
	p.away = false
	match job["kind"]:
		"rescue":
			p.room = room_at(ENTRANCE)
			var target := _best_home()
			if target >= 0:
				var c := _add_cat(target)
				rescued_count += 1
				scrap += 5
				p.cheer(8.0)
				_say("rescued", "%s carried %s home from the ruins (%s, %s)." % [p.person_name, c.cat_name, c.coat.to_lower(), "kitten" if c.kitten else "adult"], {"cat": c, "person": p})
				_experience(c, "carrying")
		"scavenge":
			p.room = room_at(ENTRANCE)
			var found := rng.randi_range(14, 26)
			scrap += found
			_say("log", "%s came back with %d scrap." % [p.person_name, found])
		"build":
			_finish_build(job["room"])
			if rooms[job["room"]]["kind"] == "construction":
				_say("built", "A new shell is dug out — pick a room for it.", {"room": job["room"]})
		"care":
			var n := 0
			for c in cats:
				if c.alive() and c.room == job["room"]:
					c.satisfy("affection", 40.0)
					c.satisfy("hygiene", 25.0)
					_experience(c, "petting")
					n += 1
			_say("log", "%s spent an hour with %d cat%s." % [p.person_name, n, "" if n == 1 else "s"])
		"observe", "go":
			pass
		"pet":
			var c := cat_by_id(job["cat"])
			if c != null and c.alive():
				c.satisfy("affection", 35.0)
				c.satisfy("hygiene", 5.0)
				_experience(c, "petting")
				p.cheer(2.0)
			p.u = p.home_u
		"eat":
			p.needs["food"] = 100.0
		"sleep":
			pass

func _free_beds() -> int:
	var total := 0
	for i in rooms.size():
		if habitable(i) and rooms[i]["kind"] != "entrance":
			total += 4 * int(rooms[i]["cells"])
	var living := 0
	for c in cats:
		if c.alive():
			living += 1
	return total - living

func _best_home() -> int:
	var best := -1
	var best_load := INF
	for i in rooms.size():
		if not habitable(i) or rooms[i]["kind"] == "entrance":
			continue
		var load := 0
		for c in cats:
			if c.alive() and c.room == i:
				load += 1
		var cap := 4 * int(rooms[i]["cells"])
		if load < cap and load < best_load:
			best_load = load
			best = i
	return best

# ------------------------------------------------------------------- cats ----
func cat_by_id(cat_id: int) -> CatSim:
	for c in cats:
		if c.id == cat_id:
			return c
	return null

func living_cats() -> Array[CatSim]:
	var out: Array[CatSim] = []
	for c in cats:
		if c.alive():
			out.append(c)
	return out

func _add_cat(room_idx: int) -> CatSim:
	var c := CatSim.new(_next_cat_id, rng.randi(), rng)
	_next_cat_id += 1
	c.kitten = rng.randf() < 0.25
	c.room = room_idx
	c.u = rng.randf_range(0.2, 0.8)
	cats.append(c)
	return c

func _cats_in(room_idx: int) -> int:
	var n := 0
	for c in cats:
		if c.alive() and c.room == room_idx:
			n += 1
	return n

## The cat meets `thing`: loves lift its mood, hates sink it, fears scare it —
## and each of those is a chance to learn something about the cat.
func _experience(c: CatSim, thing: String) -> void:
	if not c.alive() or c.experienced_today.get(thing, false):
		return
	c.experienced_today[thing] = true
	var f := c.feeling(thing)
	if f == "":
		return
	match f:
		"loves":
			c.mood_bonus = minf(30.0, c.mood_bonus + 18.0)
		"hates":
			c.mood_bonus = maxf(-30.0, c.mood_bonus - 14.0)
		"fears":
			c.needs["safety"] = maxf(0.0, c.needs["safety"] - 35.0)
			c.mood_bonus = maxf(-30.0, c.mood_bonus - 8.0)
			if not Needs.lethal(c.activity):   # a cat braving the bucket finishes its drink first
				_hide(c)
	if c.known.has(thing):
		return
	var chance := 1.0 if c.observed_hours > 0.0 else 0.4
	if rng.randf() < chance:
		c.known[thing] = f
		discoveries += 1
		var verb: String = {"loves": "LOVES", "hates": "hates", "fears": "is afraid of"}[f]
		_say("discovery", "%s %s %s!" % [c.cat_name, verb, Catalog.thing_label(thing)], {"cat": c, "thing": thing, "feeling": f})
		for p in people:
			p.cheer(3.0)

func _experience_room(room_idx: int, thing: String) -> void:
	for c in cats:
		if c.alive() and c.room == room_idx:
			_experience(c, thing)

func _hide(c: CatSim) -> void:
	var spot := _find_item(c, "safety")
	if spot.is_empty():
		_release(c)
		c.activity = "hide"
		c.activity_total = 1.0
		c.activity_left = 1.0
		return
	_use(c, spot, "safety")       # walks there, then curls up in it

## Best free item anywhere that serves `need`, weighted by tier and room bonus.
func _find_item(c: CatSim, need: String) -> Dictionary:
	var best := {}
	var best_v := 0.0
	for i in rooms.size():
		if not habitable(i):
			continue
		for item in rooms[i]["items"]:
			if item["busy"] != -1 and item["busy"] != c.id:
				continue
			var v := Catalog.item_serves(item["kind"], item["tier"], need) * room_bonus(i, need)
			if v <= 0.0:
				continue
			var feel := c.feeling(item["kind"])
			if feel == "fears":
				# only braved for a lethal need that is getting desperate
				if not (Needs.lethal(need) and c.needs[need] < 20.0):
					continue
				v *= 0.3
			if feel == "hates":
				v *= 0.5
			if feel == "loves":
				v *= 1.4
			if i != c.room:
				v *= 0.85
			if v > best_v:
				best_v = v
				best = item
	return best

## Let go of whatever the cat holds or was heading for.
func _release(c: CatSim) -> void:
	if not c.activity_item.is_empty():
		c.activity_item["busy"] = -1
		c.activity_item = {}
	if not c.pending_item.is_empty():
		c.pending_item["busy"] = -1
		c.pending_item = {}
	c.pending_need = ""

## Hours to walk between two spots, via the stairs column between floors.
func travel_hours(room_a: int, room_b: int, u_a: float, u_b: float) -> float:
	var ca: Vector2i = rooms[room_a]["cell"]
	var cb: Vector2i = rooms[room_b]["cell"]
	var cells := absi(ca.x - cb.x) + absi(ca.y - cb.y)
	return 0.05 + 0.15 * cells + 0.1 * absf(u_a - u_b)

func _walk(c: CatSim, room_idx: int, u: float, display := "walk") -> void:
	c.activity = "walk"
	c.walk_display = display
	c.target_room = room_idx
	c.target_u = clampf(u, 0.08, 0.92)
	var t := travel_hours(c.room, room_idx, c.u, c.target_u)
	c.activity_total = t
	c.activity_left = t
	c.activity_item = {}

## Head for an item and use it on arrival (reserved meanwhile).
func _use(c: CatSim, item: Dictionary, need: String) -> void:
	_release(c)
	item["busy"] = c.id
	if item["room"] != c.room or absf(item["u"] - c.u) > 0.05:
		_walk(c, item["room"], item["u"])
		c.pending_item = item
		c.pending_need = need
	else:
		_use_now(c, item, need)

func _use_now(c: CatSim, item: Dictionary, need: String) -> void:
	item["busy"] = c.id
	c.activity_item = item
	c.activity = need
	c.activity_total = float(Catalog.ITEMS[item["kind"]]["hours"])
	c.activity_left = c.activity_total
	c.room = item["room"]
	c.u = item["u"]
	_experience(c, item["kind"])

func _person_home() -> PersonSim:
	for p in people:
		if not p.away and p.room >= 0 and habitable(p.room):
			return p
	return null

func _person_in(room_idx: int) -> bool:
	for p in people:
		if not p.away and p.room == room_idx:
			return true
	return false

func _random_room(except_idx: int) -> int:
	var options: Array[int] = []
	for i in rooms.size():
		if i != except_idx and habitable(i):
			options.append(i)
	if options.is_empty():
		return except_idx
	return options[rng.randi_range(0, options.size() - 1)]

func _arrive(c: CatSim) -> void:
	c.room = c.target_room
	c.u = c.target_u
	c.activity = ""
	if not c.pending_item.is_empty():
		var item := c.pending_item
		var need := c.pending_need
		c.pending_item = {}
		c.pending_need = ""
		_use_now(c, item, need)
	elif c.pending_need == "affection":
		c.pending_need = ""
		c.activity = "affection"
		c.activity_total = 0.5
		c.activity_left = 0.5

func _tick_cat(c: CatSim, dt: float) -> void:
	if not c.alive():
		return
	var was_ok := c.state
	c.advance(dt, room_has("clinic"))
	if c.state == "dead":
		deaths += 1
		c.died_day = day
		_release(c)
		_say("death", "%s died of %s." % [c.cat_name, c.cause], {"cat": c})
		for p in people:
			p.cheer(-18.0)
		return
	if was_ok != c.state:
		if c.state == "depressed":
			_say("depressed", "%s has gone quiet — not enough %s." % [c.cat_name, Needs.CAT[c.cause]["label"].to_lower()], {"cat": c})
			for p in people:
				p.cheer(-5.0)
		else:
			_say("recovered", "%s is purring again." % c.cat_name, {"cat": c})
			for p in people:
				p.cheer(4.0)
	c.observed_hours = maxf(0.0, c.observed_hours - dt)
	if habitable(c.room):
		c.satisfy("warmth", 0.6 * dt)      # indoors is warmer than the street
	# activity in progress
	if c.activity != "":
		c.activity_left -= dt
		if c.activity_left <= 0.0:
			if c.activity == "walk":
				_arrive(c)
				return
			if not c.activity_item.is_empty():
				var item := c.activity_item
				var mult := 0.5 if (c.state == "depressed" and c.activity in ["play", "scratch"]) else 1.0
				for need in Catalog.ITEMS[item["kind"]]["serves"]:
					c.satisfy(need, Catalog.item_serves(item["kind"], item["tier"], need) * room_bonus(item["room"], need) * mult)
				item["busy"] = -1
			elif c.activity == "social":
				c.satisfy("affection", 12.0)
			elif c.activity == "affection":
				# asked a rescuer for a cuddle; a rescuer in the room obliges
				if _person_in(c.room):
					c.satisfy("affection", 40.0)
					_experience(c, "petting")
				else:
					c.satisfy("affection", 8.0)
			c.activity_item = {}
			c.activity = ""
		return
	# pick something to do: the most pressing need that something can actually serve
	for need in c.needs_by_urgency():
		if c.needs[need] >= Needs.PRESSING:
			break
		var item := _find_item(c, need)
		if not item.is_empty():
			_use(c, item, need)
			return
		if need == "affection":
			var p := _person_home()
			if p != null:
				_walk(c, p.room, p.u - 0.1)
				c.pending_need = "affection"
				return
			if _cats_in(c.room) > 1 and c.feeling("other_cats") != "hates":
				c.activity = "social"
				c.activity_total = 0.5
				c.activity_left = 0.5
				_experience(c, "other_cats")
				return
	# nothing pressing: wander, visit another room, or do zoomies when happy
	if rng.randf() < 0.35 * dt:
		var roll := rng.randf()
		if c.mood > 75.0 and roll < 0.3:
			_walk(c, c.room, 0.9 if c.u < 0.5 else 0.1, "run")
		elif roll < 0.65:
			_walk(c, _random_room(c.room), rng.randf_range(0.15, 0.85))
		else:
			_walk(c, c.room, rng.randf_range(0.15, 0.85))

# ------------------------------------------------------------------- time ----
## Advance the world by `dt` game hours.
func tick(dt: float) -> void:
	hour += dt
	while hour >= 24.0:
		hour -= 24.0
		day += 1
		_new_day()
	# weather
	if weather == "storm":
		storm_left -= dt
		if storm_left <= 0.0:
			weather = "clear"
			_say("log", "The storm has passed.")
		else:
			for c in cats:
				_experience(c, "storm")
	elif rng.randf() < 0.012 * dt:
		weather = "storm"
		storm_left = rng.randf_range(2.0, 5.0)
		_say("storm", "A storm rolls over the town.")
	if hour < 6.0 or hour >= 22.0:
		for c in cats:
			_experience(c, "night")
	# rescuers
	for p in people:
		p.advance(dt)
		if not p.idle():
			var resting: bool = p.job["kind"] in ["eat", "sleep"]
			p.job["hours_left"] -= dt * (1.0 if resting else p.efficiency())
			if p.job["kind"] == "sleep" and p.needs["sleep"] >= 100.0:
				p.job["hours_left"] = 0.0
			if p.job["kind"] == "build":
				var r: Dictionary = rooms[p.job["room"]]
				r["progress"] = 1.0 - clampf(p.job["hours_left"] / p.job["hours_total"], 0.0, 1.0)
				for c in cats:
					if c.alive() and absi(rooms[c.room]["cell"].y - r["cell"].y) <= 1:
						_experience(c, "noise")
			if p.job["hours_left"] <= 0.0:
				_finish_job(p)
		else:
			# look after themselves when nothing is asked of them
			if p.needs["food"] < 30.0:
				order_rest(p.id, "eat")
			elif p.needs["sleep"] < 25.0 and (not _someone_asleep(p) or p.needs["sleep"] < 8.0):
				order_rest(p.id, "sleep")     # take turns, so the shelter is never unattended
			else:
				var lonely := _loneliest_room()
				if lonely >= 0:
					order_care(p.id, lonely)
	# cats
	for i in rooms.size():
		if _cats_in(i) >= 4:
			_experience_room(i, "crowd")
	for c in cats:
		_tick_cat(c, dt)
	# morale drifts toward how the cats are doing
	var living := living_cats()
	if not living.is_empty():
		var avg := 0.0
		for c in living:
			avg += c.mood
		avg /= living.size()
		for p in people:
			p.needs["morale"] = move_toward(p.needs["morale"], avg, 1.0 * dt)

func _someone_asleep(except_p: PersonSim) -> bool:
	for p in people:
		if p != except_p and not p.idle() and p.job["kind"] == "sleep":
			return true
	return false

## The room whose cats most need a lap, if any cat is below 35 affection and
## nobody is already caring there.
func _loneliest_room() -> int:
	var best := -1
	var best_v := 35.0
	for c in cats:
		if not c.alive() or c.needs["affection"] >= best_v:
			continue
		var taken := false
		for p in people:
			if not p.idle() and p.job["kind"] == "care" and p.job["room"] == c.room:
				taken = true
		if not taken:
			best_v = c.needs["affection"]
			best = c.room
	return best

func _new_day() -> void:
	var happy := 0
	for c in cats:
		c.experienced_today = {}
		if c.alive() and c.mood > 65.0:
			happy += 1
	var income := happy * 3 + (5 if room_has("garden") else 0)
	scrap += income
	_say("day", "Day %d. %d happy cat%s brought in %d scrap of support." % [day, happy, "" if happy == 1 else "s", income])

# -------------------------------------------------------------------- misc ----
func _say(kind: String, text: String, data := {}) -> void:
	data["text"] = text
	log.append("D%d %02d:00  %s" % [day, int(hour), text])
	if log.size() > 200:
		log.pop_front()
	event.emit(kind, data)

## Average mood of the living cats, 0..100 — the score that matters.
func happiness() -> float:
	var living := living_cats()
	if living.is_empty():
		return 0.0
	var s := 0.0
	for c in living:
		s += c.mood
	return s / living.size()

func summary() -> String:
	var lines := ["day %d %02d:00  scrap %d  rescued %d  discoveries %d  deaths %d  happiness %.0f" % [day, int(hour), scrap, rescued_count, discoveries, deaths, happiness()]]
	for c in cats:
		var traits := []
		for t in c.known:
			traits.append("%s %s" % [c.known[t], t])
		lines.append("  %-10s %-9s mood %3.0f health %3.0f food %3.0f water %3.0f  %s  [%s] ?%d" % [
			c.cat_name, c.state, c.mood, c.health, c.needs["food"], c.needs["water"], c.activity, ", ".join(traits), c.unknown_count()])
	for p in people:
		lines.append("  %-6s food %3.0f sleep %3.0f energy %3.0f morale %3.0f  %s" % [p.person_name, p.needs["food"], p.needs["sleep"], p.needs["energy"], p.needs["morale"], p.status()])
	return "\n".join(lines)
