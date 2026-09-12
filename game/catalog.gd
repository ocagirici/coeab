## Everything the player can buy or build: items (props) in three tiers, rooms,
## and the unlock rules that gate them. Costs are in scrap.
##
## An item `serves` needs by a base amount; the tier multiplies it — a luxury
## scratching post satisfies far more scratching than a basic one. Tiers above
## basic are crafted, so they need a workshop.
class_name Catalog
extends RefCounted

const TIERS := {
	"basic":  {"label": "Basic",  "mult": 1.0, "cost": 1.0, "needs_room": "",         "rescued": 0},
	"comfy":  {"label": "Comfy",  "mult": 1.6, "cost": 2.5, "needs_room": "workshop", "rescued": 0},
	"luxury": {"label": "Luxury", "mult": 2.4, "cost": 6.0, "needs_room": "workshop", "rescued": 6},
}
const TIER_ORDER := ["basic", "comfy", "luxury"]

## kind -> label, cost, needs served (base amounts), unlock rule, use time in hours.
const ITEMS := {
	"bowl":     {"label": "Food bowl",        "cost": 12, "serves": {"food": 45},                              "hours": 0.5, "unlock": {}},
	"bucket":   {"label": "Water bucket",     "cost": 8,  "serves": {"water": 50},                             "hours": 0.3, "unlock": {}},
	"fish":     {"label": "Fish snack",       "cost": 6,  "serves": {"food": 20, "play": 10},                  "hours": 0.3, "unlock": {}},
	"box":      {"label": "Cardboard box",    "cost": 5,  "serves": {"hygiene": 30, "sleep": 20, "safety": 25, "warmth": 10}, "hours": 0.6, "unlock": {}},
	"post":     {"label": "Scratching post",  "cost": 15, "serves": {"scratch": 50},                           "hours": 0.5, "unlock": {}},
	"logs":     {"label": "Log pile",         "cost": 6,  "serves": {"scratch": 25, "warmth": 5},              "hours": 0.5, "unlock": {}},
	"yarn":     {"label": "Ball of yarn",     "cost": 8,  "serves": {"play": 40},                              "hours": 0.7, "unlock": {}},
	"mouse":    {"label": "Toy mouse",        "cost": 6,  "serves": {"play": 35},                              "hours": 0.6, "unlock": {}},
	"bed":      {"label": "Cat bed",          "cost": 20, "serves": {"sleep": 50, "warmth": 20},               "hours": 3.0, "unlock": {"rescued": 2}},
	"campfire": {"label": "Campfire",         "cost": 10, "serves": {"warmth": 45},                            "hours": 1.0, "unlock": {"rescued": 2}},
	"plant":    {"label": "Catnip planter",   "cost": 14, "serves": {"play": 20, "affection": 10},             "hours": 0.5, "unlock": {"rescued": 3}},
	"tent":     {"label": "Hideaway tent",    "cost": 25, "serves": {"safety": 45, "sleep": 25, "warmth": 15}, "hours": 2.0, "unlock": {"rescued": 3}},
	"crate":    {"label": "Perch crate",      "cost": 9,  "serves": {"play": 15, "safety": 15},                "hours": 0.5, "unlock": {"discoveries": 2}},
	"signpost": {"label": "Shelter sign",     "cost": 10, "serves": {"affection": 15},                         "hours": 0.3, "unlock": {"discoveries": 4}},
}

## Rooms: cost, build time, and a bonus multiplier on needs served inside them.
const ROOMS := {
	"dorm":         {"label": "Dormitory",  "cost": 60, "hours": 6,  "bonus": {"sleep": 1.5, "warmth": 1.3}, "unlock": {}},
	"kitchen":      {"label": "Kitchen",    "cost": 60, "hours": 6,  "bonus": {"food": 1.5},                 "unlock": {}},
	"lounge":       {"label": "Lounge",     "cost": 50, "hours": 5,  "bonus": {"play": 1.5, "scratch": 1.3}, "unlock": {"rescued": 2}},
	"water":        {"label": "Water room", "cost": 60, "hours": 6,  "bonus": {"water": 1.6},                "unlock": {"rescued": 2}},
	"storage":      {"label": "Storage",    "cost": 40, "hours": 4,  "bonus": {},                            "unlock": {"rescued": 2}},
	"workshop":     {"label": "Workshop",   "cost": 80, "hours": 8,  "bonus": {},                            "unlock": {"rescued": 3}, "cells": 2},
	"clinic":       {"label": "Clinic",     "cost": 80, "hours": 8,  "bonus": {},                            "unlock": {"rescued": 4}},
	"nursery":      {"label": "Nursery",    "cost": 50, "hours": 5,  "bonus": {"safety": 1.5, "play": 1.2},  "unlock": {"rescued": 4}},
	"garden":       {"label": "Garden",     "cost": 70, "hours": 7,  "bonus": {},                            "unlock": {"rescued": 5}},
	"power":        {"label": "Generator",  "cost": 70, "hours": 7,  "bonus": {},                            "unlock": {"rescued": 5}},
}
const DIG_COST := 15
const DIG_HOURS := 4.0
## Items a single cell can hold (a two-cell room holds twice).
const SLOTS_PER_CELL := 6

## Things a cat can love, hate or fear. Items are experienced when used or seen
## in the same room; the rest are events.
const THINGS := ["yarn", "mouse", "fish", "post", "bed", "box", "campfire", "plant", "bucket",
	"logs", "tent", "crate", "storm", "night", "crowd", "noise", "petting", "carrying", "other_cats"]
const FEARABLE := ["storm", "noise", "crowd", "campfire", "bucket", "carrying", "night", "other_cats"]
const THING_LABELS := {
	"storm": "storms", "night": "the dark", "crowd": "crowded rooms", "noise": "building noise",
	"petting": "being petted", "carrying": "being carried", "other_cats": "other cats",
}

static func thing_label(thing: String) -> String:
	if THING_LABELS.has(thing):
		return THING_LABELS[thing]
	if ITEMS.has(thing):
		return ITEMS[thing]["label"].to_lower()
	return thing

static func item_cost(kind: String, tier: String) -> int:
	return int(ceil(ITEMS[kind]["cost"] * TIERS[tier]["cost"]))

## Base satisfaction of `need` from an item of this kind and tier (before room bonus).
static func item_serves(kind: String, tier: String, need: String) -> float:
	var s: Dictionary = ITEMS[kind]["serves"]
	return float(s.get(need, 0)) * TIERS[tier]["mult"]

static func room_cells(kind: String) -> int:
	return ROOMS[kind].get("cells", 1) if ROOMS.has(kind) else 1
