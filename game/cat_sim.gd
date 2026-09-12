## One cat in the simulation: needs, mood, hidden personality and what the
## player has discovered about it. Pure data plus the mood/health rules; the
## world (ShelterSim) decides what the cat does.
class_name CatSim
extends RefCounted

const Engine_ := preload("res://addons/cat_generator/cat_engine.gd")

var id: int
var cat_seed: int
var cat_name: String
var coat: String
var kitten: bool = false

var needs: Dictionary = {}
var health := 100.0
var mood := 70.0
## Short-lived mood swing from loves/hates; decays toward zero.
var mood_bonus := 0.0
var state := "ok"            # ok | depressed | dead
var cause := ""              # why it died / is depressed, for the log
var died_day := 0
var low_mood_hours := 0.0
var good_mood_hours := 0.0

## Hidden personality. Discovered entries are copied into `known`.
var loves: Array[String] = []
var hates: Array[String] = []
var fears: Array[String] = []
var known: Dictionary = {}          # thing -> "loves" | "hates" | "fears"
var experienced_today: Dictionary = {}

var room := 0                       # index into ShelterSim.rooms
var activity := ""                  # need being satisfied, "walk", "hide", "social", or ""
var activity_item: Dictionary = {}  # the placed item in use
var activity_left := 0.0            # hours
var activity_total := 0.0           # hours the current activity started with
## Walking: where to, what to do on arrival.
var target_room := -1
var target_u := 0.5
var walk_display := "walk"          # "run" for zoomies
var pending_item: Dictionary = {}
var pending_need := ""
var observed_hours := 0.0           # > 0 while a rescuer is watching this cat
var u := 0.5                        # where in the room it stands (0..1)

func _init(new_id: int, seed_value: int, rng: RandomNumberGenerator) -> void:
	id = new_id
	cat_seed = seed_value
	var g := Engine_.make_genome(seed_value)
	cat_name = g["name"]
	coat = g["coat_name"]
	needs = Needs.fresh(Needs.CAT, 70.0)
	needs["safety"] = 60.0
	_roll_personality(rng)

func _roll_personality(rng: RandomNumberGenerator) -> void:
	var pool: Array = Catalog.THINGS.duplicate()
	pool.shuffle()
	# shuffle() uses the global RNG; draw with ours for deterministic tests
	var pick := func(from: Array) -> String:
		return from[rng.randi_range(0, from.size() - 1)]
	while loves.size() < 2:
		var t: String = pick.call(Catalog.THINGS)
		if t not in loves:
			loves.append(t)
	while hates.size() < 1:
		var t: String = pick.call(Catalog.THINGS)
		if t not in loves:
			hates.append(t)
	while fears.size() < 1:
		var t: String = pick.call(Catalog.FEARABLE)
		if t not in loves and t not in hates:
			fears.append(t)

func alive() -> bool:
	return state != "dead"

func feeling(thing: String) -> String:
	if thing in loves:
		return "loves"
	if thing in hates:
		return "hates"
	if thing in fears:
		return "fears"
	return ""

## Undiscovered personality slots, for the "???" entries in the UI.
func unknown_count() -> int:
	return loves.size() + hates.size() + fears.size() - known.size()

func _urgency(n: String) -> float:
	var v: float = needs[n]
	if Needs.lethal(n):
		v -= 25.0     # hunger and thirst jump the queue
	return v

func lowest_need() -> String:
	return needs_by_urgency()[0]

## Needs from most to least pressing.
func needs_by_urgency() -> Array[String]:
	var out: Array[String] = []
	for n in needs:
		out.append(n)
	out.sort_custom(func(a, b): return _urgency(a) < _urgency(b))
	return out

## Decay needs, settle mood, apply depression and death. Called every tick.
func advance(dt: float, in_clinic: bool) -> void:
	if not alive():
		return
	for n in needs:
		var d: float = Needs.CAT[n]["decay"]
		if state == "depressed" and (n == "play" or n == "scratch"):
			d *= 0.5      # a depressed cat stops wanting to play, which is the sad part
		needs[n] = clampf(needs[n] - d * dt, 0.0, 100.0)
	needs["safety"] = clampf(needs["safety"] + 4.0 * dt, 0.0, 100.0)
	mood_bonus = move_toward(mood_bonus, 0.0, 6.0 * dt)
	# mood: the comfort needs, dragged down hard by hunger and thirst
	var sum := 0.0
	var count := 0
	for n in needs:
		if not Needs.lethal(n):
			sum += needs[n]
			count += 1
	mood = sum / float(count)
	for n in ["food", "water"]:
		if needs[n] < 30.0:
			mood -= (30.0 - needs[n]) * 0.8
	mood = clampf(mood + mood_bonus, 0.0, 100.0)
	# depression
	if mood < Needs.LOW_MOOD:
		low_mood_hours += dt
		good_mood_hours = 0.0
	elif mood > Needs.GOOD_MOOD:
		good_mood_hours += dt
		low_mood_hours = 0.0
	if state == "ok" and low_mood_hours >= Needs.DEPRESSION_HOURS:
		state = "depressed"
		cause = _worst_mood_need()
	elif state == "depressed" and good_mood_hours >= Needs.RECOVERY_HOURS:
		state = "ok"
		cause = ""
	# health
	var drain := 0.0
	if needs["food"] <= 0.0:
		drain += 3.0
	if needs["water"] <= 0.0:
		drain += 4.0
	if state == "depressed":
		drain += 0.3
	if drain > 0.0:
		health -= drain * dt
	else:
		health = minf(100.0, health + (4.0 if in_clinic else 1.5) * dt)
	if health <= 0.0:
		health = 0.0
		state = "dead"
		cause = "thirst" if needs["water"] <= 0.0 else ("hunger" if needs["food"] <= 0.0 else "a broken heart")
		activity = ""
		activity_item = {}

func _worst_mood_need() -> String:
	var best := ""
	var best_v := INF
	for n in needs:
		if not Needs.lethal(n) and needs[n] < best_v:
			best_v = needs[n]
			best = n
	return best

func satisfy(need: String, amount: float) -> void:
	if needs.has(need):
		needs[need] = clampf(needs[need] + amount, 0.0, 100.0)

## The Cat node's mood string for this state.
func display_mood() -> String:
	if state == "dead":
		return "sleepy"
	if needs["safety"] < 40.0:
		return "afraid"
	if state == "depressed":
		return "sleepy"
	if mood > 75.0:
		return "happy"
	if mood < 40.0:
		return "angry" if needs["play"] < 25.0 else "sleepy"
	return "calm"

## 0 at the start of the current activity .. 1 at its end.
func progress() -> float:
	return 1.0 - clampf(activity_left / maxf(activity_total, 0.01), 0.0, 1.0)

## The Cat node's action for this activity.
func display_action() -> String:
	match activity:
		"walk": return walk_display
		"food": return "eat"
		"water": return "eat"
		"sleep": return "sleep"
		"scratch": return "scratch"
		"play":
			var kind: String = activity_item.get("kind", "")
			if kind == "plant":
				return "petme"
			if kind == "crate":
				return "jump" if progress() < 0.3 else "sit"
			return "jump" if progress() < 0.3 else ("run" if progress() < 0.6 else "walk")
		"affection": return "petme"
		"hygiene": return "sit"
		"warmth": return "sit"
		"safety", "hide": return "sit"
		"social": return "groom"
	if state == "depressed":
		return "sleep"
	return "idle"
