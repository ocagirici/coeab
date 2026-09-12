## Procedural 2D cat generator — genome -> pose -> flat shape list.
## MIT licensed (see LICENSE). 1:1 port of cat_engine.js; keep the two in sync.
##
## Everything is static. A "genome" is a plain Dictionary you can serialise,
## edit, or hand-author. build_shapes() returns an Array of small Dictionaries
## ({k = "e"|"p"|"l"}) in draw order, in "cat units" with the feet at y = 0 and
## the cat facing +x. CatSprite2D draws them; nothing here touches the scene tree.
class_name CatEngine
extends RefCounted

const ACTIONS := ["idle", "walk", "run", "jump", "sleep", "scratch", "beg", "sit", "groom", "petme", "stretch", "eat", "fall"]
const MOODS := ["calm", "happy", "angry", "afraid", "alert", "sleepy"]
const PATTERNS := ["solid", "tabby", "tuxedo", "calico", "points", "bicolor"]
const EAR_SHAPES := ["pointed", "rounded", "tufted", "folded"]
const HEAD_SHAPES := ["round", "wedge", "broad"]
const TAIL_TYPES := ["long", "plume", "kinked"]
const EYE_SHAPES := ["round", "almond", "wide"]
const COLLARS := ["none", "collar", "bell", "bandana"]

## Seconds per loop for each action — feed this to your animation clock.
const DURATION := {
	"idle": 2.6, "walk": 0.8, "run": 0.46, "jump": 1.25, "sleep": 4.6, "scratch": 1.7,
	"sit": 3.2, "groom": 2.4, "petme": 3.0, "stretch": 3.0, "eat": 1.7, "fall": 1.1, "beg": 1.9,
}

const TAU_ := 6.283185307179586
const WHITE_FUR := Color(0.965, 0.953, 0.933)

## xorshift32 — produces the same stream as the JS generator for a given seed.
class Rng extends RefCounted:
	var s: int
	func _init(seed_value: int) -> void:
		s = seed_value & 0xFFFFFFFF
		if s == 0:
			s = 0x9E3779B9
	func nextf() -> float:
		s = (s ^ ((s << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
		s = (s ^ (s >> 17)) & 0xFFFFFFFF
		s = (s ^ ((s << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float(s) / 4294967296.0
	func rr(a: float, b: float) -> float:
		return a + (b - a) * nextf()
	func pick(arr: Array):
		return arr[int(nextf() * arr.size())]
	func idx(n: int) -> int:
		return int(nextf() * n)
	func chance(p: float) -> bool:
		return nextf() < p

const COATS := [
	["Midnight", 250, 12, 14], ["Charcoal", 220, 8, 26], ["Slate", 212, 12, 46],
	["Silver", 208, 8, 70], ["Snow", 44, 16, 91], ["Cream", 38, 42, 84],
	["Butter", 42, 58, 70], ["Ginger", 27, 68, 55], ["Marmalade", 18, 74, 47],
	["Cocoa", 22, 38, 30], ["Fawn", 30, 30, 62], ["Smoke", 268, 10, 38],
]
const IRIS := [
	[44, 88, 52], [34, 82, 48], [96, 46, 42], [140, 34, 40],
	[22, 72, 46], [205, 62, 58], [193, 34, 74], [50, 46, 46],
]
const NAMES := ["Biscuit", "Pepper", "Mochi", "Juniper", "Waffle", "Onyx", "Clover", "Nimbus",
	"Pickle", "Saffron", "Dusty", "Marlowe", "Tofu", "Bramble", "Comet", "Olive", "Rusty",
	"Poppy", "Basil", "Winter", "Miso", "Hazel", "Domino", "Sprocket", "Fig", "Cinder",
	"Noodle", "Willow", "Ash", "Butterbean"]

# ---------------------------------------------------------------- colour ----
static func hsl(h: float, sat: float, light: float) -> Color:
	h = fposmod(h, 360.0) / 360.0
	sat = clampf(sat, 0.0, 100.0) / 100.0
	light = clampf(light, 0.0, 100.0) / 100.0
	var q := (light * (1.0 + sat)) if light < 0.5 else (light + sat - light * sat)
	var p := 2.0 * light - q
	return Color(_hue(p, q, h + 1.0 / 3.0), _hue(p, q, h), _hue(p, q, h - 1.0 / 3.0))

static func _hue(p: float, q: float, t: float) -> float:
	t = fposmod(t, 1.0)
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 0.5:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * (2.0 / 3.0 - t) * 6.0
	return p

static func shade(c: Color, amt: float) -> Color:
	if amt >= 0.0:
		return Color(c.r + (1.0 - c.r) * amt, c.g + (1.0 - c.g) * amt, c.b + (1.0 - c.b) * amt)
	return Color(c.r * (1.0 + amt), c.g * (1.0 + amt), c.b * (1.0 + amt))

# ---------------------------------------------------------------- genome ----
## Deterministic: the same seed always yields the same cat.
static func make_genome(seed_value: int) -> Dictionary:
	var r := Rng.new(seed_value)
	var coat: Array = r.pick(COATS)
	var bh: float = coat[1] + r.rr(-6.0, 6.0)
	var bs: float = coat[2] * r.rr(0.85, 1.15)
	var bl: float = coat[3] * r.rr(0.92, 1.08)
	var base := hsl(bh, bs, bl)
	var pat := r.idx(PATTERNS.size())
	var accent_coat: Array = r.pick(COATS)
	var accent := hsl(accent_coat[1], accent_coat[2], accent_coat[3])
	var e1: Array = r.pick(IRIS)
	var e2: Array = r.pick(IRIS)
	var g := {
		"seed": seed_value,
		"name": r.pick(NAMES),
		"coat_name": coat[0],
		"hsl_base": [bh, bs, bl],
		"base": base,
		"accent": shade(base, -0.38) if PATTERNS[pat] == "tabby" else accent,
		"pattern": pat,
		"pattern_count": int(r.rr(4, 9)),
		"pattern_strength": r.rr(0.55, 1.0),
		"eye": {
			"color": hsl(e1[0], e1[1], e1[2]),
			"color2": hsl(e2[0], e2[1], e2[2]),
			"hetero": r.chance(0.12),
			"shape": r.idx(3),
			"size": r.rr(0.85, 1.2),
			"pupil": r.rr(0.25, 0.8),
		},
		"ear": {
			"shape": r.idx(4),
			"size": r.rr(0.26, 0.46),
			"tuft": r.rr(0.4, 1.0) if r.chance(0.35) else 0.0,
			"notch": (1 if r.chance(0.5) else 2) if r.chance(0.16) else 0,
		},
		"head": {"shape": r.idx(3), "size": r.rr(0.88, 1.14), "cheek": r.rr(0.0, 1.0)},
		"tail": {"type": r.idx(3), "length": r.rr(1.7, 2.7), "fluff": r.rr(0.0, 1.0)},
		"body": {"build": r.rr(0.0, 1.0), "size": r.rr(0.86, 1.16), "fur": r.rr(0.0, 1.0)},
		"whisker": r.rr(0.2, 1.0),
		"collar": {
			"type": (1 + r.idx(3)) if r.chance(0.28) else 0,
			"color": hsl(r.rr(0, 360), r.rr(45, 80), r.rr(40, 58)),
		},
	}
	g["body"]["legs"] = r.rr(0.86, 1.14)   # drawn last: existing seeds keep their other traits
	return refresh_palette(g)

## Call after editing hsl_base or pattern.
static func refresh_palette(g: Dictionary) -> Dictionary:
	var h: Array = g["hsl_base"]
	g["base"] = hsl(h[0], h[1], h[2])
	var base: Color = g["base"]
	g["dark"] = shade(base, -0.42)
	g["light"] = shade(base, 0.34)
	g["belly"] = shade(base, 0.5)
	# a hand-picked accent wins; otherwise tabby derives its markings from the coat
	if PATTERNS[g["pattern"]] == "tabby" and not g.get("lock_accent", false):
		g["accent"] = shade(base, -0.38)
	return g

# ------------------------------------------------------------------ pose ----
static func _dims(g: Dictionary) -> Dictionary:
	var s: float = g["body"]["size"]
	var b: float = g["body"]["build"]
	return {
		"L": 30.0 * s * lerpf(1.06, 0.9, b),
		"H": 8.2 * s * lerpf(0.86, 1.18, b),
		"leg": 12.6 * s * lerpf(1.08, 0.9, b) * g["body"].get("legs", 1.0),
		"head_r": 9.6 * g["head"]["size"] * s,
	}

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _gait(ph: float, stride: float, lift: float, duty: float) -> Vector2:
	if ph < duty:
		return Vector2(stride * (0.5 - ph / duty), 0.0)
	var u := (ph - duty) / (1.0 - duty)
	return Vector2(stride * (-0.5 + _ease(u)), lift * sin(u * PI))

static func _base_pose(g: Dictionary, t: float) -> Dictionary:
	var d := _dims(g)
	var breath := sin(t * TAU_ * 0.75)
	return {
		"d": d,
		"torso": {"x": 0.0, "y": -(d["leg"] + d["H"] * 0.5), "ang": 0.0,
			"len": d["L"], "h": d["H"] * (1.0 + 0.018 * breath)},
		"neck_len": d["H"] * 1.12, "neck_ang": -0.82,
		"head_tilt": 0.0, "head_r": d["head_r"], "head_bob": 0.0,
		"legs": [
			{"u": -0.54, "dz": -1.9, "hind": true, "far": true, "dx": -0.6, "dy": 0.0, "lift": 0.0, "ground": true, "fold": false},
			{"u": 0.5, "dz": -1.6, "hind": false, "far": true, "dx": -0.2, "dy": 0.0, "lift": 0.0, "ground": true, "fold": false},
			{"u": -0.54, "dz": 1.2, "hind": true, "far": false, "dx": 0.4, "dy": 0.0, "lift": 0.0, "ground": true, "fold": false},
			{"u": 0.5, "dz": 1.0, "hind": false, "far": false, "dx": 0.8, "dy": 0.0, "lift": 0.0, "ground": true, "fold": false},
		],
		"tail": {"ang": -PI + 0.55, "curl": -1.9, "hook": 0.0, "len": d["L"] * 0.4 * g["tail"]["length"], "quiver": 0.0},
		"ear_rot": 0.0, "ear_flat": 0.0,
		"eye_open": 1.0, "eye_scale": 1.0, "pupil_mul": 1.0, "mouth": 0.0, "tongue": 0.0,
		"puff": 0.0, "hackle": 0.0, "shadow": 1.0, "tuck_head": false, "curl": 0.0, "arch": 0.0,
	}

static func _set_ground(l: Dictionary, dx: float, lift: float) -> void:
	l["ground"] = true
	l["dx"] = dx
	l["lift"] = lift

static func _set_free(l: Dictionary, dx: float, dy: float) -> void:
	l["ground"] = false
	l["dx"] = dx
	l["dy"] = dy

static func _apply_action(P: Dictionary, g: Dictionary, action: String, t: float) -> void:
	var d: Dictionary = P["d"]
	var L: Array = P["legs"]
	var lg: float = d["L"]
	var leg: float = d["leg"]
	var hh: float = d["H"]
	var torso: Dictionary = P["torso"]
	match action:
		"walk", "run":
			var run := action == "run"
			var stride := leg * (0.8 if run else 0.62)
			var lift := leg * (0.44 if run else 0.24)
			var offs := [0.52, 0.04, 0.6, 0.0] if run else [0.5, 0.75, 0.0, 0.25]
			var duty := 0.46 if run else 0.68
			for i in 4:
				var st := _gait(fposmod(t + offs[i], 1.0), stride, lift, duty)
				_set_ground(L[i], st.x + (-1.0 if L[i]["hind"] else 1.0), st.y)
			if run:
				torso["y"] -= absf(sin(t * TAU_)) * leg * 0.16
				torso["ang"] = sin(t * TAU_) * 0.13
			P["tail"]["ang"] = -PI + (0.72 if run else 0.58)
			P["tail"]["curl"] = -1.55 + sin(t * TAU_) * 0.45
			P["head_bob"] = (sin(t * TAU_ * 2.0) * 1.2) if run else 0.0
		"jump":
			var body_lift := 0.0
			var pitch := 0.0
			var tuck := 0.0
			if t < 0.18:
				var u := t / 0.18
				body_lift = -leg * 0.42 * _ease(u); pitch = 0.1 * u; tuck = 0.2 * u
			elif t < 0.5:
				var u2 := (t - 0.18) / 0.32
				body_lift = lerpf(-leg * 0.42, leg * 1.55, _ease(u2))
				pitch = lerpf(0.1, -0.36, _ease(u2)); tuck = lerpf(0.2, 1.0, u2)
			elif t < 0.82:
				var u3 := (t - 0.5) / 0.32
				body_lift = lerpf(leg * 1.55, 0.0, _ease(u3))
				pitch = lerpf(-0.36, 0.22, _ease(u3)); tuck = lerpf(1.0, 0.35, u3)
			else:
				var u4 := (t - 0.82) / 0.18
				body_lift = -leg * 0.3 * sin(u4 * PI)
				pitch = lerpf(0.22, 0.0, _ease(u4)); tuck = 0.35 * (1.0 - u4)
			torso["y"] -= body_lift
			torso["ang"] = pitch
			var air := clampf(body_lift / (leg * 0.9), 0.0, 1.0)
			_set_free(L[0], -lg * 0.1 + air * lg * 0.12, leg * lerpf(1.0, 0.42, tuck))
			_set_free(L[1], lg * 0.06 + air * lg * 0.2, leg * lerpf(1.0, 0.5, tuck))
			_set_free(L[2], -lg * 0.06 + air * lg * 0.14, leg * lerpf(1.0, 0.36, tuck))
			_set_free(L[3], lg * 0.1 + air * lg * 0.24, leg * lerpf(1.0, 0.44, tuck))
			P["tail"]["ang"] = -PI + 0.9 + air * 0.55
			P["tail"]["curl"] = -0.7 + air * 0.5
			P["shadow"] = 1.0 - air * 0.6
		"fall":
			var w := sin(t * TAU_)
			torso["y"] -= leg * 0.5
			torso["ang"] = -0.12 + w * 0.16
			_set_free(L[0], -lg * 0.16, leg * 0.62)
			_set_free(L[1], lg * 0.2, leg * 0.5)
			_set_free(L[2], -lg * 0.22, leg * 0.5)
			_set_free(L[3], lg * 0.26, leg * 0.4)
			P["tail"]["ang"] = -PI + 1.5
			P["tail"]["curl"] = -0.35 + w * 0.4
			P["ear_flat"] = 0.7; P["pupil_mul"] = 1.5; P["mouth"] = 0.55; P["shadow"] = 0.25
		"sit":
			torso["ang"] = -0.55
			torso["y"] = -(leg * 0.62 + hh * 0.5)
			P["neck_ang"] = -0.95
			_set_ground(L[0], lg * 0.06, 0.0); _set_ground(L[2], lg * 0.09, 0.0)
			L[0]["fold"] = true; L[2]["fold"] = true
			_set_ground(L[1], -lg * 0.01, 0.0); _set_ground(L[3], lg * 0.03, 0.0)
			P["tail"]["ang"] = -PI + 0.1
			P["tail"]["curl"] = -2.1 + sin(t * TAU_ * 0.5) * 0.25
			P["head_bob"] = sin(t * TAU_ * 0.6) * 0.4
			P["eye_open"] = 0.12 if fposmod(t * 0.75 + 0.3, 1.0) < 0.05 else 1.0
		"scratch":
			var ph := fposmod(t * 2.4, 1.0)
			var rake := _ease(ph / 0.4) if ph < 0.4 else 1.0 - _ease((ph - 0.4) / 0.6)
			torso["ang"] = -0.58
			torso["y"] = -(leg * 0.7 + hh * 0.5)
			P["neck_ang"] = -0.82
			_set_ground(L[0], lg * 0.07, 0.0); L[0]["fold"] = true
			_set_ground(L[2], lg * 0.1, 0.0); L[2]["fold"] = true
			# both front paws out front and high, alternating the downstroke
			_set_free(L[1], lg * 0.5, -leg * (0.16 + 0.3 * rake))
			_set_free(L[3], lg * 0.56, -leg * (0.16 + 0.3 * (1.0 - rake)))
			P["tail"]["ang"] = -PI + 0.2
			P["tail"]["curl"] = -1.7
			P["head_tilt"] = -0.2
			P["mouth"] = 0.25 * rake
			P["pupil_mul"] = 0.85
		"beg":
			# scratch's rear-up posture, both front paws paddling together
			var php := fposmod(t * 2.0, 1.0)
			var paddle := _ease(php / 0.45) if php < 0.45 else 1.0 - _ease((php - 0.45) / 0.55)
			torso["ang"] = -0.98                                   # sits up tall
			torso["y"] = -(leg * 0.6 + hh * 0.5)
			P["neck_ang"] = -0.72
			_set_ground(L[0], lg * 0.12, 0.0); L[0]["fold"] = true
			_set_ground(L[2], lg * 0.16, 0.0); L[2]["fold"] = true
			# both front paws in phase — the difference from scratch, which alternates
			_set_free(L[1], lg * (0.2 + 0.05 * paddle), leg * (0.2 - 0.34 * paddle))
			_set_free(L[3], lg * (0.3 + 0.05 * paddle), leg * (0.14 - 0.34 * paddle))
			P["tail"]["ang"] = -PI + 0.1
			P["tail"]["curl"] = -2.2
			P["head_tilt"] = 0.04 + paddle * 0.06
			P["mouth"] = 0.14 + paddle * 0.22
			P["eye_open"] = 1.0
			P["pupil_mul"] = 1.3
			P["ear_rot"] = 0.26
		"groom":
			var lick := sin(fposmod(t * 1.5, 1.0) * TAU_ * 2.0) * 0.5 + 0.5
			torso["ang"] = -0.5
			torso["y"] = -(leg * 0.6 + hh * 0.5)
			_set_ground(L[0], -lg * 0.05, 0.0); L[0]["fold"] = true
			_set_ground(L[2], 0.0, 0.0); L[2]["fold"] = true
			_set_ground(L[1], lg * 0.02, 0.0)
			_set_free(L[3], lg * 0.2, leg * 0.72)
			P["neck_ang"] = -0.2 - lick * 0.35
			P["head_tilt"] = 0.5 + lick * 0.2
			P["tongue"] = 0.4 + lick * 0.6
			P["eye_open"] = 0.35
			P["tail"]["ang"] = -PI + 0.15; P["tail"]["curl"] = -2.3
		"sleep":
			var br := sin(t * TAU_) * 0.5 + 0.5
			P["curl"] = 1.0
			torso["y"] = -(hh * 1.05 + 1.0)
			torso["len"] = lg * 0.82
			torso["h"] = hh * (1.32 + 0.05 * br)
			torso["ang"] = 0.06
			P["neck_ang"] = 0.55; P["neck_len"] = lg * 0.2
			P["head_tilt"] = 0.35
			P["tuck_head"] = true
			for i in 4:
				_set_free(L[i], (-1.0 if L[i]["hind"] else 1.0) * lg * 0.16, hh * 0.72)
				L[i]["fold"] = true
			P["tail"]["ang"] = -PI + 0.05
			P["tail"]["curl"] = -3.3
			P["tail"]["len"] = lg * 0.39 * g["tail"]["length"]
			P["eye_open"] = 0.0; P["ear_rot"] = -0.18; P["shadow"] = 1.15
		"stretch":
			var u5 := _ease(sin(t * TAU_ - PI / 2.0) * 0.5 + 0.5)
			torso["ang"] = 0.42 * u5                                 # nose down, rump up
			torso["y"] = -(leg * (1.0 - 0.12 * u5) + hh * 0.5)
			P["neck_ang"] = -0.5 - 0.05 * u5                         # head stays up, not on the floor
			P["head_tilt"] = 0.06 * u5
			_set_ground(L[0], -lg * (0.04 + 0.07 * u5), 0.0)
			_set_ground(L[2], -lg * (0.01 + 0.06 * u5), 0.0)
			_set_ground(L[1], lg * (0.1 + 0.36 * u5), 0.0)           # front paws reach out front
			_set_ground(L[3], lg * (0.15 + 0.38 * u5), 0.0)
			P["tail"]["ang"] = -PI + 1.2 + u5 * 0.5
			P["tail"]["curl"] = -0.5
			P["mouth"] = 0.75 * u5; P["eye_open"] = 1.0 - 0.85 * u5; P["tongue"] = 0.5 * u5
		"eat":
			var bob := sin(t * TAU_ * 3.0) * 0.5 + 0.5
			torso["ang"] = 0.16
			torso["y"] = -(leg * 0.9 + hh * 0.5)
			P["neck_ang"] = 0.35 + bob * 0.2
			P["head_tilt"] = 0.62
			P["mouth"] = bob * 0.5
			P["tongue"] = bob * 0.35
			_set_ground(L[0], -lg * 0.06, 0.0); _set_ground(L[2], 0.0, 0.0)
			_set_ground(L[1], lg * 0.06, 0.0); _set_ground(L[3], lg * 0.12, 0.0)
			P["tail"]["ang"] = -PI + 0.55
			P["tail"]["curl"] = -1.1 + sin(t * TAU_) * 0.3
			P["eye_open"] = 0.5
		"petme":
			# rises onto straight legs and pushes the spine up into the hand
			var u6 := _ease(sin(t * TAU_ - PI / 2.0) * 0.5 + 0.5)
			P["arch"] = u6
			torso["y"] = -(leg * (1.0 + 0.1 * u6) + hh * 0.5)
			torso["ang"] = 0.06 * u6
			_set_ground(L[0], -lg * (0.04 - 0.02 * u6), 0.0)
			_set_ground(L[2], lg * 0.02, 0.0)
			_set_ground(L[1], lg * (0.02 + 0.04 * u6), 0.0)
			_set_ground(L[3], lg * (0.06 + 0.04 * u6), 0.0)
			P["neck_ang"] = -0.7 + 0.24 * u6
			P["head_tilt"] = 0.16 * u6
			P["tail"]["ang"] = -PI / 2.0 - 0.05
			P["tail"]["curl"] = -0.1
			P["tail"]["hook"] = 1.5 + 0.35 * u6
			P["ear_rot"] = 0.1
			P["eye_open"] = 1.0 - 0.72 * u6
			P["mouth"] = 0.1 * u6
		_:
			var br2 := sin(t * TAU_)
			torso["y"] -= br2 * 0.4
			P["head_bob"] = br2 * 0.35
			P["tail"]["ang"] = -PI + 0.5 + sin(t * TAU_ * 0.5) * 0.14
			P["tail"]["curl"] = -1.85 + sin(t * TAU_ * 0.5 + 0.6) * 0.35
			P["eye_open"] = 0.1 if fposmod(t * 0.6 + 0.17, 1.0) < 0.045 else 1.0
			P["ear_rot"] = 0.22 if fposmod(t * 0.37, 1.0) < 0.06 else 0.0

## Moods may widen eyes the action left open, but never re-open eyes the action
## shut (sleep, groom, a blink, the squint mid-stretch) — a sleeping cat stays asleep.
static func _widen_eyes(P: Dictionary, amt: float) -> void:
	if P["eye_open"] >= 0.5:
		P["eye_open"] = maxf(P["eye_open"], amt)

static func _apply_mood(P: Dictionary, g: Dictionary, mood: String, t: float, action: String) -> void:
	var d: Dictionary = P["d"]
	var torso: Dictionary = P["torso"]
	var grounded := action != "jump" and action != "fall"
	match mood:
		"happy":
			if P["curl"] < 1.0:
				P["tail"]["ang"] = -PI / 2.0 - 0.06
				P["tail"]["curl"] = -0.12
				P["tail"]["hook"] = 2.0
			P["ear_rot"] = 0.18
			P["eye_open"] = P["eye_open"] * 0.82
			P["mouth"] = maxf(P["mouth"], 0.12)
			P["pupil_mul"] = P["pupil_mul"] * 1.05
		"angry":
			P["puff"] = 1.0; P["hackle"] = 1.0
			P["ear_flat"] = 1.0; P["ear_rot"] = -0.55
			P["pupil_mul"] = P["pupil_mul"] * 0.22
			P["mouth"] = maxf(P["mouth"], 0.6)
			_widen_eyes(P, 0.9)
			if grounded:
				torso["ang"] -= 0.08
				torso["y"] -= d["H"] * 0.12
				P["tail"]["ang"] = -PI + 0.12
				P["tail"]["curl"] = -0.35 + sin(t * TAU_ * 2.0) * 0.7
		"afraid":
			P["puff"] = 0.75; P["hackle"] = 0.5
			P["ear_flat"] = 1.0; P["ear_rot"] = -0.7
			P["pupil_mul"] = P["pupil_mul"] * 1.85
			P["eye_scale"] = P["eye_scale"] * 1.25   # saucer eyes
			_widen_eyes(P, 1.0)
			if grounded:
				torso["y"] += d["leg"] * 0.34
				torso["ang"] += 0.05
				P["neck_ang"] += 0.3
				P["head_tilt"] += 0.1
				for l in P["legs"]:
					if l["ground"]:
						l["dx"] = l["dx"] * 0.55
				P["tail"]["ang"] = 1.5
				P["tail"]["curl"] = -2.4 + sin(t * TAU_) * 0.1
		"alert":
			P["ear_rot"] = 0.3
			P["pupil_mul"] = P["pupil_mul"] * 1.3
			_widen_eyes(P, 1.0)
			if grounded and P["curl"] < 1.0:
				P["neck_ang"] -= 0.22
				P["tail"]["ang"] = -PI + 0.72
				P["tail"]["curl"] = -0.55 + sin(t * TAU_ * 0.7) * 0.18
		"sleepy":
			P["eye_open"] = P["eye_open"] * 0.32
			P["ear_rot"] = -0.12
			P["pupil_mul"] = P["pupil_mul"] * 1.15
			if grounded:
				P["neck_ang"] += 0.2
				P["head_bob"] += sin(t * TAU_ * 0.4) * 0.9
				P["tail"]["curl"] = P["tail"]["curl"] * 0.7
		_:
			P["tail"]["curl"] += sin(t * TAU_ * 0.5) * 0.12

## Torso-normalised (u along length, v across height) -> world point.
static func tp(P: Dictionary, u: float, v: float) -> Vector2:
	var T: Dictionary = P["torso"]
	var ca := cos(T["ang"])
	var sa := sin(T["ang"])
	var uu: float = u * T["len"] * 0.5
	var vv: float = v * T["h"]
	return Vector2(T["x"] + uu * ca - vv * sa, T["y"] + uu * sa + vv * ca)

## Head-normalised (u forward, v down, in head radii) -> world point.
static func hp(P: Dictionary, u: float, v: float) -> Vector2:
	var fa: float = P["face_ang"]
	var r: float = P["head_r"]
	var fc := cos(fa)
	var fs := sin(fa)
	var c: Vector2 = P["head"]
	return Vector2(c.x + (u * fc - v * fs) * r, c.y + (u * fs + v * fc) * r)

static func _ik(a: Vector2, p: Vector2, l1: float, l2: float, flip: float) -> Array:
	var delta := p - a
	var dist := maxf(delta.length(), 0.001)
	var maxd := (l1 + l2) * 0.998
	if dist > maxd:
		delta *= maxd / dist
		dist = maxd
	var ang := atan2(delta.y, delta.x)
	var b := acos(clampf((dist * dist + l1 * l1 - l2 * l2) / (2.0 * dist * l1), -1.0, 1.0))
	var kn := ang + b * flip
	return [a + Vector2(cos(kn), sin(kn)) * l1, a + delta]

static func _tail_points(origin: Vector2, ang: float, curl: float, length: float, type_idx: int, quiver: float, hook: float) -> PackedVector2Array:
	# Type never scales length — that is the length gene's job alone.
	var n := 10
	var total := length
	var step := total / float(n)
	var pts := PackedVector2Array([origin])
	var hook_from := int(n * 0.62)
	var hook_span := maxi(1, n - hook_from)
	var a := ang
	var p := origin
	for i in range(1, n + 1):
		var u := float(i) / float(n)
		var bend := curl / float(n)
		if i > hook_from:
			bend += hook / float(hook_span)
		if type_idx == 2 and i == n - 3:
			bend += 1.1
		a += bend + quiver * sin(u * 9.0) * 0.05
		p += Vector2(cos(a), sin(a)) * step
		pts.push_back(p)
	return pts

## Keys a caller may pass in `overrides` to pose()/build_shapes(). Applied after
## action and mood, so they always win. Multipliers stack on whatever the mood
## did; the rest replace the value outright.
const OVERRIDE_MULTIPLY := ["eye_scale", "pupil_scale"]
const OVERRIDE_SET := ["eye_open", "mouth", "tongue", "ear_rot", "ear_flat", "puff", "hackle", "head_tilt"]

static func _apply_overrides(P: Dictionary, o: Dictionary) -> void:
	if o.is_empty():
		return
	if o.has("eye_scale"):
		P["eye_scale"] = P["eye_scale"] * float(o["eye_scale"])
	if o.has("pupil_scale"):
		P["pupil_mul"] = P["pupil_mul"] * float(o["pupil_scale"])
	for k in OVERRIDE_SET:
		if o.has(k):
			P[k] = float(o[k])

## `overrides` (optional) is a Dictionary of runtime face controls — see
## OVERRIDE_MULTIPLY / OVERRIDE_SET. Use it for things the game decides moment
## to moment: saucer eyes on a spooked cat, forced blinks, a specific mouth.
static func pose(g: Dictionary, action: String, mood: String, t: float, overrides: Dictionary = {}) -> Dictionary:
	var P := _base_pose(g, t)
	_apply_action(P, g, action, t)
	_apply_mood(P, g, mood, t, action)
	_apply_overrides(P, overrides)
	# resolve
	var T: Dictionary = P["torso"]
	var nb := tp(P, 0.7, -0.42)
	var na: float = T["ang"] + P["neck_ang"]
	var head := Vector2(
		nb.x + cos(na) * P["neck_len"],
		nb.y + sin(na) * P["neck_len"] + P["head_bob"])
	if P["tuck_head"]:
		head = Vector2(nb.x + P["neck_len"] * 0.75, nb.y + P["neck_len"] * 0.35)
	P["head"] = head
	P["face_ang"] = T["ang"] + P["head_tilt"]
	P["neck_base"] = nb
	for l in P["legs"]:
		var a := tp(P, l["u"], 0.1)
		l["ax"] = a.x + l["dz"]
		l["ay"] = a.y
		var target := Vector2(l["ax"] + l["dx"], (-l["lift"]) if l["ground"] else (l["ay"] + l["dy"]))
		l["px"] = target.x
		l["py"] = target.y
		# Cats are digitigrade: they stand on the toes with a long near-vertical
		# metatarsus/metacarpus, so each limb is three segments, not two.
		# hind:  hip -> stifle (points FORWARD) -> hock (points BACK) -> paw
		# front: shoulder -> elbow (points BACK) -> carpus -> paw
		var anchor := Vector2(l["ax"], l["ay"])
		var reach: float = P["d"]["leg"] + P["d"]["H"] * 0.4        # anchor height when standing
		var pastern: float = reach * (0.3 if l["hind"] else 0.22)   # metatarsus / metacarpus
		# the hock/carpus sits above the paw, biased toward vertical
		var v := anchor - target
		v = v / maxf(v.length(), 0.001)
		var bias := Vector2(v.x * 0.32, v.y * 0.32 - 0.68).normalized()
		var wpt := target + bias * pastern
		# Bone lengths are CONSTANTS derived from the standing drop — never from the
		# current target, or the limb would stretch as the paw moves. Their sum
		# exceeds the drop, which is what produces the resting bend: a shallow one in
		# front (the foreleg reads as a column) and the deep hock zigzag behind.
		var drop := reach - pastern
		# The foreleg is a near-column: its bones total only 1.10x the drop, so the
		# elbow swings ~2.6 units and stays tucked inside the chest. Only the hind
		# limb gets the deep hock zigzag (1.26x), or the two cross under the belly.
		var r := _ik(anchor, wpt, drop * (0.56 if l["hind"] else 0.46),
			drop * (0.7 if l["hind"] else 0.64), -1.0 if l["hind"] else 1.0)
		l["chain"] = PackedVector2Array([anchor, r[0], r[1], target])
		l["knee"] = r[0]
		l["paw"] = target
	var hip := tp(P, -0.86, -0.3)
	P["tail"]["pts"] = _tail_points(hip, P["tail"]["ang"] + T["ang"] * 0.6,
		P["tail"]["curl"], P["tail"]["len"], g["tail"]["type"], P["tail"]["quiver"], P["tail"]["hook"])
	return P

# ---------------------------------------------------------------- shapes ----
static func _e(x: float, y: float, rx: float, ry: float, rot: float, f: Color, a := 1.0) -> Dictionary:
	return {"k": "e", "x": x, "y": y, "rx": rx, "ry": ry, "rot": rot, "f": f, "a": a}

static func _p(pts: PackedVector2Array, f: Color, a := 1.0) -> Dictionary:
	return {"k": "p", "p": pts, "f": f, "a": a}

static func _l(pts: PackedVector2Array, w: float, f: Color, a := 1.0) -> Dictionary:
	return {"k": "l", "p": pts, "w": w, "f": f, "a": a}

## Irregular closed blob — coat patches read as fur, not as stamped circles.
static func _blob(c: Vector2, rx: float, ry: float, rot: float, seed_value: float, n := 14, amp := 0.15) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in n:
		var a := (float(i) / float(n)) * TAU_
		var r := 1.0 + amp * sin(i * 1.7 + seed_value) + amp * 0.55 * sin(i * 2.9 + seed_value * 1.7)
		var ux := cos(a) * rx * r
		var uy := sin(a) * ry * r
		out.push_back(Vector2(c.x + ux * cr - uy * sr, c.y + ux * sr + uy * cr))
	return out

static func _fur_ring(c: Vector2, rx: float, ry: float, rot: float, spikes: int, amp: float, phase: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	var n := spikes * 2
	for i in n:
		var a := (float(i) / float(n)) * TAU_
		var r := 1.0 + (0.0 if i % 2 == 1 else amp) * (0.7 + 0.3 * sin(i * 1.7 + phase))
		var ux := cos(a) * rx * r
		var uy := sin(a) * ry * r
		out.push_back(Vector2(c.x + ux * cr - uy * sr, c.y + ux * sr + uy * cr))
	return out

static func _strip(pts: PackedVector2Array, w0: float, w1: float) -> PackedVector2Array:
	var n := pts.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var dir: Vector2
		if i == 0:
			dir = pts[1] - pts[0]
		elif i == n - 1:
			dir = pts[i] - pts[i - 1]
		else:
			dir = pts[i + 1] - pts[i - 1]
		if dir.length() < 0.0001:
			dir = Vector2.RIGHT
		var w := lerpf(w0, w1, float(i) / float(maxi(1, n - 1)))
		var nrm := Vector2(-dir.y, dir.x).normalized() * w
		left.push_back(pts[i] + nrm)
		right.push_back(pts[i] - nrm)
	var out := left
	for i in range(n - 1, -1, -1):
		out.push_back(right[i])
	return out

## Signed field for the body mass (torso ellipse union chest ball): < 0 = inside.
static func body_field(P: Dictionary, p: Vector2) -> float:
	var T: Dictionary = P["torso"]
	var ca := cos(T["ang"])
	var sa := sin(T["ang"])
	var d := p - Vector2(T["x"], T["y"])
	var lx := d.x * ca + d.y * sa
	var ly := -d.x * sa + d.y * ca
	var ax: float = lx / (T["len"] * 0.5)
	var ay: float = ly / T["h"]
	var f1 := ax * ax + ay * ay - 1.0
	var c := tp(P, 0.52, 0.08)
	var cr: float = T["h"] * 0.87
	var e := p - c
	var f2 := (e.x * e.x + e.y * e.y) / (cr * cr) - 1.0
	return minf(f1, f2)

## The two points where the head outline crosses the body outline (the neck line).
## Walks the head's perimeter and bisects each sign change. Empty unless exactly two.
static func head_body_chord(P: Dictionary, hrx: float, hry: float, hrot: float) -> Array:
	var n := 72
	var cs := cos(hrot)
	var sn := sin(hrot)
	var head: Vector2 = P["head"]
	var at := func(a: float) -> Vector2:
		var ux := cos(a) * hrx
		var uy := sin(a) * hry
		return Vector2(head.x + ux * cs - uy * sn, head.y + ux * sn + uy * cs)
	var hits: Array = []
	var prev_a := 0.0
	var prev_in := body_field(P, at.call(0.0)) < 0.0
	for i in range(1, n + 1):
		var a := (float(i) / float(n)) * TAU_
		var inside := body_field(P, at.call(a)) < 0.0
		if inside != prev_in:
			var lo := prev_a
			var hi := a
			for _k in 16:
				var mid := (lo + hi) * 0.5
				if (body_field(P, at.call(mid)) < 0.0) == prev_in:
					lo = mid
				else:
					hi = mid
			hits.append(at.call((lo + hi) * 0.5))
		prev_a = a
		prev_in = inside
	return hits if hits.size() == 2 else []

static func _ear(P: Dictionary, g: Dictionary, side: float) -> Dictionary:
	var e: Dictionary = g["ear"]
	var tufted: bool = EAR_SHAPES[e["shape"]] == "tufted"
	var h: float = 0.45 + e["size"] * (1.15 if tufted else 0.95)
	var bu := 0.1 if side > 0.0 else -0.44
	var bv := -0.76
	var hw: float = (0.24 + e["size"] * 0.15) * (0.82 if tufted else 1.0)
	var a: float = (0.34 if side > 0.0 else -0.06) + P["ear_rot"] * (1.0 if side > 0.0 else 0.8)
	a -= P["ear_flat"] * 1.3 * (1.0 if side > 0.0 else 0.85)
	var tip_u := bu + sin(a) * h
	var tip_v := bv - cos(a) * h
	var A := hp(P, bu - hw, bv + 0.16)
	var B := hp(P, bu + hw, bv + 0.08)
	var tip := hp(P, tip_u, tip_v)
	var shape: String = EAR_SHAPES[e["shape"]]
	var pts := PackedVector2Array()
	if shape == "rounded":
		var m1 := hp(P, lerpf(bu - hw, tip_u, 0.72) - 0.05, lerpf(bv, tip_v, 0.8))
		var m2 := hp(P, lerpf(bu + hw, tip_u, 0.72) + 0.05, lerpf(bv, tip_v, 0.76))
		pts = PackedVector2Array([A, m1, tip, m2, B])
	elif shape == "folded":
		var k1 := hp(P, lerpf(bu - hw, tip_u, 0.7), lerpf(bv, tip_v, 0.72))
		var fold := hp(P, tip_u + sin(a + 1.5) * 0.34, tip_v + 0.3)
		pts = PackedVector2Array([A, k1, fold, B])
	else:
		pts = PackedVector2Array([A, tip, B])
	var notch: int = e["notch"]
	if (notch == 1 and side > 0.0) or (notch == 2 and side < 0.0):
		var n1 := hp(P, lerpf(bu - hw, tip_u, 0.44), lerpf(bv, tip_v, 0.48))
		var n2 := hp(P, lerpf(bu - hw, tip_u, 0.56) + 0.13, lerpf(bv, tip_v, 0.6))
		var n3 := hp(P, lerpf(bu - hw, tip_u, 0.74), lerpf(bv, tip_v, 0.76))
		pts = PackedVector2Array([A, n1, n2, n3, tip, B])
	var centre := (A + B + tip) / 3.0
	var inner := PackedVector2Array()
	for q in [A, tip, B]:
		inner.push_back(q.lerp(centre, 0.36))
	return {"p": pts, "inner": inner, "tip": tip, "a": A, "b": B}

static func _eye(P: Dictionary, g: Dictionary, side: float, out: Array) -> void:
	var eye: Dictionary = g["eye"]
	var open: float = clampf(P["eye_open"], 0.0, 1.0)
	var r: float = P["head_r"]
	# eye_scale is the runtime "saucer eyes" knob (mood + overrides). Bigger eyes
	# drift apart a little so the two never merge; the cap keeps them on the head.
	var scl: float = clampf(P["eye_scale"], 0.4, 2.5)
	var spread := (scl - 1.0) * 0.07
	var c := hp(P, (0.42 + spread) if side > 0.0 else (-0.3 - spread), -0.06)
	var es: float = minf(eye["size"] * r * 0.25 * scl, r * 0.4)
	var shape: String = EYE_SHAPES[eye["shape"]]
	var rx := es * (1.35 if shape == "almond" else (1.05 if shape == "wide" else 1.0))
	var ry := es * (0.72 if shape == "almond" else (1.2 if shape == "wide" else 1.0))
	if side < 0.0:
		rx *= 0.92; ry *= 0.94
	var rot: float = P["face_ang"] + (0.06 if side > 0.0 else -0.06)
	var iris: Color = eye["color"] if (side > 0.0 or not eye["hetero"]) else eye["color2"]
	if open < 0.12:
		out.push_back(_l(PackedVector2Array([Vector2(c.x - rx, c.y), Vector2(c.x + rx, c.y + ry * 0.15)]),
			maxf(1.0, es * 0.32), g["dark"]))
		return
	out.push_back(_e(c.x, c.y, rx, ry * open, rot, shade(iris, -0.55)))
	out.push_back(_e(c.x, c.y, rx * 0.9, ry * open * 0.9, rot, iris))
	var pw := clampf(eye["pupil"] * P["pupil_mul"], 0.06, 1.15)
	out.push_back(_e(c.x, c.y, rx * 0.9 * lerpf(0.14, 0.92, clampf(pw, 0.0, 1.0)),
		ry * open * 0.92, rot, Color(0.078, 0.063, 0.094)))
	out.push_back(_e(c.x - rx * 0.3, c.y - ry * open * 0.34, rx * 0.2, ry * open * 0.2, rot, Color.WHITE, 0.75))
	if open < 0.85:
		out.push_back(_l(PackedVector2Array([Vector2(c.x - rx, c.y - ry * open), Vector2(c.x + rx, c.y - ry * open * 0.82)]),
			maxf(1.0, es * 0.24), g["dark"], 0.8))

static func _push_leg(s: Array, P: Dictionary, g: Dictionary, l: Dictionary, col: Color, far: bool, cap := Color(0, 0, 0, 0)) -> void:
	var w: float = P["d"]["leg"] * (0.12 + g["body"]["build"] * 0.035) * (0.9 if far else 1.0) \
		* (1.0 + g["body"]["fur"] * 0.12 + P["puff"] * 0.22)
	var pat: String = PATTERNS[g["pattern"]]
	var c: PackedVector2Array = l["chain"]
	var paw: Vector2 = c[3]
	# one limb, thick at the haunch and tapering to the ankle, with a rounded
	# cap where it meets the torso so the join reads as a shoulder/haunch
	s.push_back(_e(c[0].x, c[0].y, w * 1.72, w * 1.72, 0.0, col if cap.a == 0.0 else cap))
	s.push_back(_p(_strip(c, w * 1.6, w * 0.44), col))
	var pr: float = P["d"]["leg"] * 0.055 + w * 0.44
	s.push_back(_e(paw.x, paw.y, pr * 1.5, pr, 0.0, col))
	var sock := Color(0, 0, 0, 0)
	if pat == "tuxedo":
		sock = WHITE_FUR
	elif pat == "points":
		sock = g["dark"]
	if sock.a > 0.0:
		var sc: Color = sock.lerp(Color(0.07, 0.063, 0.094), 0.42) if far else sock
		s.push_back(_p(_strip(PackedVector2Array([c[2], paw]), w * 0.58, w * 0.44), sc))
		s.push_back(_e(paw.x, paw.y, pr * 1.5, pr, 0.0, sc))

## The whole cat as a draw-ordered Array of shape Dictionaries.
static func build_shapes(g: Dictionary, action: String, mood: String, t: float, overrides: Dictionary = {}) -> Array:
	var P := pose(g, action, mood, t, overrides)
	var s: Array = []
	var base: Color = g["base"]
	var dark: Color = g["dark"]
	var light: Color = g["light"]
	var accent: Color = g["accent"]
	var far_c: Color = base.lerp(Color(0.07, 0.063, 0.094), 0.42)
	var T: Dictionary = P["torso"]
	var pat: String = PATTERNS[g["pattern"]]
	var fur: float = g["body"]["fur"]
	var puff: float = P["puff"]
	var th: float = T["h"]
	var tl: float = T["len"]

	s.push_back(_e(T["x"], -1.2, tl * 0.55 * P["shadow"], 3.4 * P["shadow"], 0.0, Color.BLACK, 0.2 * P["shadow"]))

	# tail
	var plume: bool = TAIL_TYPES[g["tail"]["type"]] == "plume"
	var tw: float = 1.7 + g["tail"]["fluff"] * 1.1 + fur * 0.4 + puff * 1.9
	var tw_tip: float = tw * (1.35 if plume else 0.62) + g["tail"]["fluff"] * 0.7
	var tpts: PackedVector2Array = P["tail"]["pts"]
	var tn := tpts.size()
	s.push_back(_p(_strip(tpts, tw, tw_tip), base))
	for i in range(1, tn - 1):                       # round every bend, kink included
		var jr := lerpf(tw, tw_tip, float(i) / float(maxi(1, tn - 1)))
		s.push_back(_e(tpts[i].x, tpts[i].y, jr, jr, 0.0, base))
	if pat == "tabby":
		var i := 1
		while i < tn:
			var rr2 := lerpf(tw, tw_tip, float(i) / float(maxi(1, tn - 1))) * 1.02
			s.push_back(_e(tpts[i].x, tpts[i].y, rr2, rr2, 0.0, accent, 0.9 * g["pattern_strength"]))
			i += 2
	elif pat == "points" or pat == "bicolor":
		var cut := maxi(1, int(tn * 0.55))
		s.push_back(_p(_strip(tpts.slice(cut), lerpf(tw, tw_tip, float(cut) / float(maxi(1, tn - 1))), tw_tip),
			dark if pat == "points" else accent))
	var tip := tpts[tn - 1]
	var tip_col := base
	if pat == "points":
		tip_col = dark
	elif pat == "bicolor":
		tip_col = accent
	elif plume:
		tip_col = light
	s.push_back(_e(tip.x, tip.y, tw_tip, tw_tip, 0.0, tip_col))

	for l in P["legs"]:
		if l["far"]:
			_push_leg(s, P, g, l, far_c, true)

	# fur silhouette + hackles
	var amp := 0.05 + fur * 0.1 + puff * 0.3
	s.push_back(_p(_fur_ring(Vector2(T["x"], T["y"]), tl * 0.52, th * 1.06, T["ang"], 15, amp, float(g["seed"] % 7)), base))
	if P["hackle"] > 0.0:
		var hk := PackedVector2Array()
		for i in 8:
			var u := -0.6 + (float(i) / 7.0) * 1.1
			hk.push_back(tp(P, u, -1.0))
			hk.push_back(tp(P, u + 0.05, -1.0 - (0.35 + 0.35 * sin(i * 1.3)) * P["hackle"]))
		s.push_back(_p(hk, dark, 0.9 * P["hackle"]))

	# torso masses
	s.push_back(_e(T["x"], T["y"], tl * 0.5, th, T["ang"], base))
	var rump := tp(P, -0.52, -0.06)
	var chest := tp(P, 0.52, 0.08)
	s.push_back(_e(rump.x, rump.y, th * 0.92, th * 0.98, T["ang"], base))
	s.push_back(_e(chest.x, chest.y, th * 0.88, th * 0.84, T["ang"], base))
	var bl := tp(P, 0.0, 0.6)
	s.push_back(_e(bl.x, bl.y, tl * 0.32, th * 0.3, T["ang"], g["belly"], 0.5))
	if P["arch"] > 0.0:
		var hm := tp(P, -0.06, -0.72 - 0.3 * P["arch"])
		s.push_back(_e(hm.x, hm.y, tl * 0.36, th * (0.45 + 0.4 * P["arch"]), T["ang"], base))

	# Near legs go UNDER the coat pattern so a patch paints across the haunch,
	# the way markings actually run over a cat's leg. The hip cap uses the body
	# colour, or it punches a visible disc out of whatever patch it lands on.
	var near_leg := base.lerp(dark, 0.14)
	for l in P["legs"]:
		if not l["far"]:
			_push_leg(s, P, g, l, near_leg, false, base)

	# coat pattern on the torso and haunch
	if pat == "tabby":
		var n: int = g["pattern_count"]
		for i in n:
			var u := -0.62 + (float(i) / float(maxi(1, n - 1))) * 1.15
			var w := 0.055 + 0.02 * sin(i * 2.1)
			var hgt := -1.0 + 0.42 + 0.16 * sin(i * 1.7)
			s.push_back(_p(PackedVector2Array([tp(P, u - w, -0.95), tp(P, u + w, -0.95),
				tp(P, u + w * 0.5, hgt), tp(P, u - w * 0.5, hgt)]), accent, 0.9 * g["pattern_strength"]))
	elif pat == "tuxedo":
		var bib := tp(P, 0.58, 0.52)
		s.push_back(_e(bib.x, bib.y, th * 0.46, th * 0.5, T["ang"], WHITE_FUR, 0.95))
		var bel := tp(P, 0.0, 0.66)
		s.push_back(_e(bel.x, bel.y, tl * 0.26, th * 0.24, T["ang"], WHITE_FUR, 0.85))
	elif pat == "calico":
		var spots := [[-0.42, -0.3, 0.42], [0.14, -0.42, 0.32], [-0.06, 0.2, 0.34], [0.46, -0.1, 0.26]]
		for i in spots.size():
			var c := tp(P, spots[i][0], spots[i][1])
			s.push_back(_p(_blob(c, th * spots[i][2] * 1.25, th * spots[i][2], T["ang"],
				float(g["seed"] % 13) + i * 2.3, 13, 0.19),
				accent if i % 2 == 1 else shade(base, -0.5), 0.92 * g["pattern_strength"]))
	elif pat == "bicolor":
		var c2 := tp(P, -0.46, -0.06)
		s.push_back(_p(_blob(c2, tl * 0.3, th * 0.92, T["ang"], float(g["seed"] % 11), 16, 0.13), accent, 0.95))


	# neck + head
	var head: Vector2 = P["head"]
	var nb: Vector2 = P["neck_base"]
	var neck_w: float = th * (0.85 + fur * 0.22 + puff * 0.4)
	s.push_back(_l(PackedVector2Array([nb, head]), neck_w, base))

	var hshape: String = HEAD_SHAPES[g["head"]["shape"]]
	var hr: float = P["head_r"]
	var hrx := hr * (1.14 if hshape == "broad" else (0.94 if hshape == "wedge" else 1.02))
	var hry := hr * (0.96 if hshape == "broad" else (1.04 if hshape == "wedge" else 1.0))
	var hrot: float = P["face_ang"]

	for side in [-1.0, 1.0]:
		var E := _ear(P, g, side)
		s.push_back(_p(E["p"], far_c if side < 0.0 else base))
		if pat == "points":
			s.push_back(_p(E["p"], dark, 0.5))
		s.push_back(_p(E["inner"], base.lerp(Color(0.918, 0.675, 0.698), 0.62), 0.45 if side < 0.0 else 0.8))
		if g["ear"]["tuft"] > 0.3 or EAR_SHAPES[g["ear"]["shape"]] == "tufted":
			var tk: float = maxf(0.75, g["ear"]["tuft"]) if EAR_SHAPES[g["ear"]["shape"]] == "tufted" else g["ear"]["tuft"]
			for i in 2:
				var k := 0.34 + i * 0.24
				var b0: Vector2 = (E["a"] as Vector2).lerp(E["tip"], k)
				var b1 := Vector2(
					lerpf(b0.x, (E["b"] as Vector2).x, 0.3) + ((E["a"] as Vector2).x - (E["b"] as Vector2).x) * 0.1 * tk,
					b0.y + ((E["tip"] as Vector2).y - (E["a"] as Vector2).y) * 0.16 * tk)
				s.push_back(_l(PackedVector2Array([b0, b1]), maxf(0.7, hr * 0.07), light, 0.45 if side < 0.0 else 0.8))

	if puff > 0.0 or fur > 0.5:
		s.push_back(_p(_fur_ring(head, hrx * 1.02, hry * 1.02, hrot, 13, 0.04 + fur * 0.08 + puff * 0.16, 2.0), base))
	s.push_back(_e(head.x, head.y, hrx, hry, hrot, base))
	# Cheeks sit out at the jawline so the slider actually moves the outline, but
	# the range is deliberately small: flush at 0, a soft jowl at 1 — no ruff.
	var ck: float = g["head"]["cheek"]
	var c1 := hp(P, 0.46, 0.38)
	var c0 := hp(P, -0.48, 0.34)
	var cw := hrx * (0.48 + ck * 0.26)
	var chh := hry * (0.32 + ck * 0.14)
	s.push_back(_e(c1.x, c1.y, cw, chh, hrot, base))
	s.push_back(_e(c0.x, c0.y, cw * 0.94, chh * 0.96, hrot, base))

	# face markings
	if pat == "points":
		var m := hp(P, 0.08, 0.3)
		s.push_back(_e(m.x, m.y, hrx * 0.52, hry * 0.48, hrot, dark, 0.7))
	elif pat == "tabby":
		for i in 3:
			s.push_back(_l(PackedVector2Array([hp(P, -0.24 + i * 0.24, -0.72), hp(P, -0.18 + i * 0.2, -0.28)]),
				hrx * 0.1, accent, 0.85 * g["pattern_strength"]))
	elif pat == "tuxedo" or pat == "bicolor":
		var m2 := hp(P, 0.1, 0.24)
		s.push_back(_e(m2.x, m2.y, hrx * 0.26, hry * 0.62, hrot, WHITE_FUR, 0.95))
	elif pat == "calico":
		var m3 := hp(P, -0.42, -0.28)
		s.push_back(_e(m3.x, m3.y, hrx * 0.46, hry * 0.42, hrot, accent, 0.9))

	# muzzle, nose, mouth
	var mz := hp(P, 0.1, 0.44)
	s.push_back(_e(mz.x, mz.y, hrx * 0.32, hry * 0.24, hrot, shade(base, 0.3), 0.9))
	var nose := hp(P, 0.14, 0.3)
	s.push_back(_e(nose.x, nose.y, hrx * 0.1, hry * 0.085, hrot, dark.lerp(Color(0.886, 0.58, 0.612), 0.55)))
	# mouth — philtrum down from the nose, then the two-arc cat "w"
	var mw := maxf(1.1, hrx * 0.085)
	var chin: float = 0.62 + P["mouth"] * 0.2
	# starts clear of the nose (its lower edge sits at ~0.385 head radii)
	s.push_back(_l(PackedVector2Array([hp(P, 0.14, 0.46), hp(P, 0.14, chin)]), mw, dark, 0.9))
	var arc_w: float = 0.24 + P["mouth"] * 0.06
	for dir in [1.0, -1.0]:
		var p := PackedVector2Array()
		for i in 7:
			var u := float(i) / 6.0
			var iu := 1.0 - u
			# quadratic bezier: corner of the mouth swings out and back up
			var bu: float = iu * iu * 0.14 + 2.0 * iu * u * (0.14 + dir * arc_w * 0.62) + u * u * (0.14 + dir * arc_w)
			# corners end level with the start, never above it — an upswept pair reads
			# as a permanent smile
			var bv: float = iu * iu * chin + 2.0 * iu * u * (chin + 0.14 + P["mouth"] * 0.12) + u * u * (chin + 0.03)
			p.push_back(hp(P, bu, bv))
		s.push_back(_l(p, mw, dark, 0.9))
	if P["mouth"] > 0.35:
		var mo := hp(P, 0.14, 0.56 + P["mouth"] * 0.1)
		s.push_back(_e(mo.x, mo.y, hrx * 0.19, hry * 0.17 * P["mouth"], hrot, Color(0.169, 0.102, 0.125)))
		var f1 := hp(P, 0.3, 0.48)
		var f2 := hp(P, 0.24, 0.64)
		s.push_back(_p(PackedVector2Array([f1, f2, Vector2(f1.x - hrx * 0.12, f1.y + hry * 0.03)]), Color(1, 0.98, 0.957), 0.95))
	if P["tongue"] > 0.0:
		var tg := hp(P, 0.14, 0.62 + P["tongue"] * 0.16)
		s.push_back(_e(tg.x, tg.y, hrx * 0.16, hry * 0.13 * P["tongue"], hrot, Color(0.906, 0.482, 0.557)))

	# collar / accessory — X and Y are where the head outline meets the body outline;
	# the collar is a straight strap along that chord. Drawn before the whiskers
	# and eyes so the face sits over it.
	var collar: String = COLLARS[g["collar"]["type"]]
	if collar != "none":
		var col: Color = g["collar"]["color"]
		var chord := head_body_chord(P, hrx, hry, hrot)
		var X: Vector2
		var Y: Vector2
		if chord.size() == 2:
			X = chord[0]
			Y = chord[1]
		else:
			# head clear of the body (airborne poses): fall back to the neck's own width
			var u := (nb - head)
			u /= maxf(u.length(), 0.001)
			var w := th * 0.55
			X = head + u * hr - Vector2(u.y, -u.x) * w
			Y = head + u * hr + Vector2(u.y, -u.x) * w
		if Y.y < X.y:
			var swap := X
			X = Y
			Y = swap
		var cd := Y - X
		var clen := maxf(cd.length(), 0.001)
		var bn := Vector2(-cd.y / clen, cd.x / clen)
		var bt := maxf(0.7, hr * 0.085)
		if collar == "bandana":
			var mid := (X + Y) * 0.5
			s.push_back(_p(PackedVector2Array([X, Y,
				Vector2(mid.x + (nb.x - head.x) / maxf((nb - head).length(), 0.001) * hr * 0.1,
					mid.y + clen * 0.95)]), col, 0.96))
		s.push_back(_p(PackedVector2Array([X + bn * bt, Y + bn * bt, Y - bn * bt, X - bn * bt]),
			shade(col, -0.28) if collar == "bandana" else col))
		if collar == "bell":
			var bell := Y - (cd / clen) * hr * 0.12 + Vector2(0.0, hr * 0.14)
			s.push_back(_e(bell.x, bell.y, hr * 0.14, hr * 0.14, 0.0, Color(0.941, 0.757, 0.294)))
			s.push_back(_e(bell.x, bell.y + hr * 0.05, hr * 0.05, hr * 0.038, 0.0, Color(0.541, 0.416, 0.071)))
	# whiskers — endpoints sit on a circle of radius wl around each root, so every
	# whisker is exactly the same length.
	var wl: float = 0.4 + g["whisker"] * 0.55
	var fan := [-0.34, 0.0, 0.34]
	for i in 3:
		var a1: float = fan[i]
		var ru: float = 0.38 + i * 0.06
		var ex := cos(a1) * wl
		var ey := sin(a1) * wl
		s.push_back(_l(PackedVector2Array([hp(P, 0.24, ru), hp(P, 0.24 + ex, ru + ey)]),
			maxf(0.55, hr * 0.045), Color(0.965, 0.937, 0.894), 0.5))
		s.push_back(_l(PackedVector2Array([hp(P, -0.02, ru), hp(P, -0.02 - ex, ru + ey)]),
			maxf(0.5, hr * 0.04), Color(0.965, 0.937, 0.894), 0.28))

	_eye(P, g, -1.0, s)
	_eye(P, g, 1.0, s)
	if mood == "angry":
		for side2 in [1.0, -1.0]:
			s.push_back(_l(PackedVector2Array([
				hp(P, 0.14 if side2 > 0.0 else -0.5, -0.32),
				hp(P, 0.5 if side2 > 0.0 else -0.14, -0.2)]), maxf(1.0, hrx * 0.09), dark, 0.85))

	return s

# ---------------------------------------------------------------- bounds ----
## Silhouette bbox in cat units. Never hardcode fit constants against it —
## a long tail can make a cat 1.6x wider than its body.
static func bounds(g: Dictionary, action: String, mood: String, t: float) -> Rect2:
	return bounds_of_shapes(build_shapes(g, action, mood, t))

static func bounds_of_shapes(shapes: Array) -> Rect2:
	var x0 := INF
	var y0 := INF
	var x1 := -INF
	var y1 := -INF
	for sh in shapes:
		if sh["k"] == "e":
			var r: float = maxf(sh["rx"], sh["ry"])
			x0 = minf(x0, sh["x"] - r); x1 = maxf(x1, sh["x"] + r)
			y0 = minf(y0, sh["y"] - r); y1 = maxf(y1, sh["y"] + r)
		else:
			var pad: float = (sh["w"] * 0.5) if sh["k"] == "l" else 0.0
			for p in sh["p"]:
				x0 = minf(x0, p.x - pad); x1 = maxf(x1, p.x + pad)
				y0 = minf(y0, p.y - pad); y1 = maxf(y1, p.y + pad)
	return Rect2(x0, y0, x1 - x0, y1 - y0)

## Union bbox across actions and phases — use this to pick ONE scale for a whole
## animation or spritesheet, so the cat does not resize between frames.
static func bounds_over(g: Dictionary, actions: Array, mood: String, frames: int) -> Rect2:
	var b := Rect2()
	var first := true
	for a in actions:
		for f in frames:
			var c := bounds(g, a, mood, float(f) / float(frames))
			b = c if first else b.merge(c)
			first = false
	return b

## Scale + origin that fits the whole silhouette into box, bottom-aligned and
## horizontally centred on the bbox (not on the feet). max_scale caps zoom.
## Returns {"scale", "origin" (Vector2), "bounds" (Rect2)}.
static func fit_box(g: Dictionary, actions: Array, mood: String, frames: int,
		box: Vector2, margin := 0.92, max_scale := 0.0) -> Dictionary:
	var b := bounds_over(g, actions, mood, frames)
	var scale := minf(box.x * margin / maxf(b.size.x, 0.001), box.y * margin / maxf(b.size.y, 0.001))
	if max_scale > 0.0:
		scale = minf(scale, max_scale)
	return {
		"scale": scale, "bounds": b,
		"origin": Vector2(
			box.x * 0.5 - (b.position.x + b.size.x * 0.5) * scale,
			box.y - (box.y - b.size.y * scale) * 0.5 - b.end.y * scale),
	}

# ------------------------------------------------------------------ draw ----
## Draws a shape list into any CanvasItem (call from _draw()).
static func draw_shapes(ci: CanvasItem, shapes: Array) -> void:
	for sh in shapes:
		var col: Color = sh["f"]
		col.a *= sh["a"]
		match sh["k"]:
			"e":
				ci.draw_colored_polygon(_ellipse_poly(Vector2(sh["x"], sh["y"]),
					maxf(0.01, sh["rx"]), maxf(0.01, sh["ry"]), sh["rot"]), col)
			"p":
				var pts: PackedVector2Array = sh["p"]
				if pts.size() >= 3:
					ci.draw_colored_polygon(pts, col)
			"l":
				var lp: PackedVector2Array = sh["p"]
				if lp.size() >= 2:
					ci.draw_polyline(lp, col, maxf(0.4, sh["w"]), true)
					# round the joints so limbs read as limbs
					var r := maxf(0.4, sh["w"]) * 0.5
					for i in range(1, lp.size() - 1):
						ci.draw_circle(lp[i], r, col)

static func _ellipse_poly(c: Vector2, rx: float, ry: float, rot: float, segments := 22) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in segments:
		var a := (float(i) / float(segments)) * TAU_
		var ux := cos(a) * rx
		var uy := sin(a) * ry
		out.push_back(Vector2(c.x + ux * cr - uy * sr, c.y + ux * sr + uy * cr))
	return out
