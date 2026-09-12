## One of the two rescuers. Needs make them faster or slower, never dead.
class_name PersonSim
extends RefCounted

var id: int
var person_name: String
var needs: Dictionary = {}
var job: Dictionary = {}        # {"kind", "hours_left", "hours_total", ...} or empty when idle
var room := 0                   # where they are shown; -1 when out on the street
var away := false
## Where in the room they stand (0..1); home_u is their usual spot.
var home_u := 0.8
var u := 0.8

const JOB_ENERGY := {           # energy spent per hour on the job
	"rescue": 8.0, "scavenge": 7.0, "build": 8.0, "care": 3.0, "observe": 1.0, "pet": 1.0, "go": 2.0, "eat": 0.0, "sleep": 0.0,
}

func _init(new_id: int, name_value: String) -> void:
	id = new_id
	person_name = name_value
	home_u = 0.76 if new_id == 0 else 0.92
	u = home_u
	needs = Needs.fresh(Needs.PERSON, 80.0)
	needs["energy"] = 100.0

func idle() -> bool:
	return job.is_empty()

## 0.4 .. 1.0 — how fast this person gets things done right now.
func efficiency() -> float:
	var e: float = 0.5 + 0.5 * (needs["food"] + needs["sleep"] + needs["energy"]) / 300.0
	if needs["morale"] < 30.0:
		e *= 0.8
	return clampf(e, 0.45, 1.0)

func advance(dt: float) -> void:
	for n in needs:
		needs[n] = clampf(needs[n] - Needs.PERSON[n]["decay"] * dt, 0.0, 100.0)
	if idle():
		needs["energy"] = minf(100.0, needs["energy"] + 10.0 * dt)
	else:
		var kind: String = job["kind"]
		needs["energy"] = clampf(needs["energy"] - JOB_ENERGY.get(kind, 5.0) * dt, 0.0, 100.0)
		if kind == "sleep":
			needs["sleep"] = minf(100.0, needs["sleep"] + 14.0 * dt)
			needs["energy"] = minf(100.0, needs["energy"] + 12.0 * dt)

func cheer(amount: float) -> void:
	needs["morale"] = clampf(needs["morale"] + amount, 0.0, 100.0)

func status() -> String:
	if idle():
		return "idle"
	return "%s (%dh left)" % [job.get("text", job["kind"]), ceili(job["hours_left"])]
