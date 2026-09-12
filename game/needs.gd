## Need definitions for cats and rescuers. A need runs 0 (desperate) .. 100 (content).
##
## Lethal needs (food, water) drain health when they sit at zero, and health at
## zero is death. Every other need only feeds mood — and a cat whose mood stays
## low for long enough becomes depressed, which is miserable but survivable.
class_name Needs
extends RefCounted

## Cat needs: `decay` per game hour, `lethal` decides depression vs death.
const CAT := {
	"food":      {"decay": 4.0, "lethal": true,  "label": "Food"},
	"water":     {"decay": 5.0, "lethal": true,  "label": "Water"},
	"sleep":     {"decay": 3.0, "lethal": false, "label": "Sleep"},
	"scratch":   {"decay": 2.0, "lethal": false, "label": "Scratching"},
	"play":      {"decay": 2.5, "lethal": false, "label": "Play"},
	"affection": {"decay": 2.0, "lethal": false, "label": "Affection"},
	"hygiene":   {"decay": 2.0, "lethal": false, "label": "Litter"},
	"warmth":    {"decay": 1.2, "lethal": false, "label": "Warmth"},
	"safety":    {"decay": 0.0, "lethal": false, "label": "Safety"},   # only fear lowers it; it heals on its own
}

## Rescuer needs. Rescuers never die — low needs just make them slow and glum.
const PERSON := {
	"food":   {"decay": 4.0, "label": "Food"},
	"sleep":  {"decay": 3.0, "label": "Sleep"},
	"energy": {"decay": 0.0, "label": "Energy"},   # spent by jobs, regained by resting
	"morale": {"decay": 0.4, "label": "Morale"},
}

## Below this a need counts as "pressing" and a cat goes looking for a fix.
const PRESSING := 55.0
## Mood below this for DEPRESSION_HOURS hours = depressed.
const LOW_MOOD := 30.0
const DEPRESSION_HOURS := 12.0
## Mood above this for RECOVERY_HOURS hours lifts depression.
const GOOD_MOOD := 55.0
const RECOVERY_HOURS := 10.0

static func lethal(need: String) -> bool:
	return CAT.has(need) and CAT[need]["lethal"]

static func fresh(defs: Dictionary, value := 85.0) -> Dictionary:
	var out := {}
	for k in defs:
		out[k] = value
	return out
