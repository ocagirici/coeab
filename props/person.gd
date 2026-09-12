## An animated rescuer (East or Bool), rigged from the part SVGs that
## tools/make_people.py writes into res://art/props/people/.
##
## The rig is procedural: legs, arms, body and head are separate sprites
## pivoting at hip, shoulder and neck, and each `state` drives them from a
## clock — idle breathing, a walk cycle, hammering (with a hammer), a crouched
## cuddle with floating hearts, watching, eating, lying asleep, and carrying a
## rescued cat home. Origin is at the feet, like Cat and Prop.
##
##   var east := Person.new()
##   east.kind = "east"
##   east.pixel_scale = 2.0
##   east.state = "walk"
##   east.facing_left = true
class_name Person
extends Node2D

const DIR := "res://art/props/people/"
const PX_PER_UNIT := 4.0
const PARTS := ["shadow", "leg_back", "leg_front", "body", "arm_back", "arm_front", "head"]
const STATES := ["idle", "walk", "work", "care", "observe", "eat", "sleep", "carry"]
## Pivots in source-canvas pixels: hips, shoulders, neck. `ground` is the
## ground line, `hand` the front hand (where tools and cats go).
const RIGS := {
	"east": {"ground": 292.0, "hand": Vector2(90, 158), "pivots": {
		"shadow": Vector2(60, 292), "leg_back": Vector2(52, 192), "leg_front": Vector2(72, 192),
		"body": Vector2(62, 196), "arm_back": Vector2(40, 106), "arm_front": Vector2(87, 106), "head": Vector2(61, 92)}},
	"bool": {"ground": 300.0, "hand": Vector2(96, 182), "pivots": {
		"shadow": Vector2(60, 300), "leg_back": Vector2(50, 198), "leg_front": Vector2(73, 198),
		"body": Vector2(63, 204), "arm_back": Vector2(37, 108), "arm_front": Vector2(91, 108), "head": Vector2(62, 102)}},
}
const CARRY_SECONDS := 3.0

@export var kind: String = "east":
	set(value):
		kind = value
		_build()

## Pixels per cat unit — match the rooms and cats around them.
@export var pixel_scale: float = 2.0:
	set(value):
		pixel_scale = value
		_build()

## One of STATES. Setting "carry" directly does nothing; call carry().
var state: String = "idle":
	set(value):
		if _carry_left > 0.0 or value == state:
			return
		state = value
		_t = 0.0

var facing_left: bool = false:
	set(value):
		facing_left = value
		scale = Vector2(-1.0 if value else 1.0, 1.0)
		if _zz:
			_zz.scale.x = -1.0 if value else 1.0

var _rig: Node2D
var _sprites: Dictionary = {}
var _base: Dictionary = {}
var _hammer: Sprite2D
var _zz: Label
var _carried: Cat
var _carry_left := 0.0
var _heart_timer := 0.0
var _t := 0.0

func _ready() -> void:
	_build()

func _build() -> void:
	for child in get_children():
		child.queue_free()
	_sprites = {}
	_base = {}
	_carried = null
	if not RIGS.has(kind):
		push_warning("Person: no rig for '%s'" % kind)
		return
	var rig: Dictionary = RIGS[kind]
	var k := pixel_scale / PX_PER_UNIT
	var ground: float = rig["ground"]
	_rig = Node2D.new()
	_rig.name = "Rig"
	add_child(_rig)
	for part in PARTS:
		var s := Sprite2D.new()
		s.name = part
		s.centered = false
		var pivot: Vector2 = rig["pivots"][part]
		s.offset = -pivot
		s.texture = load(DIR + kind + "_" + part + ".svg")
		s.scale = Vector2.ONE * k
		s.position = (pivot - Vector2(60.0, ground)) * k
		_rig.add_child(s)
		_sprites[part] = s
		_base[part] = s.position
	_hammer = Sprite2D.new()
	_hammer.centered = false
	_hammer.texture = load(DIR + "hammer.svg")
	_hammer.offset = Vector2(-12, -44)
	_hammer.position = rig["hand"] - rig["pivots"]["arm_front"]
	_hammer.rotation = 0.35
	_hammer.visible = false
	_sprites["arm_front"].add_child(_hammer)
	_zz = Label.new()
	_zz.text = "z z"
	_zz.visible = false
	_zz.add_theme_font_size_override("font_size", 13)
	_zz.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_zz.scale.x = -1.0 if facing_left else 1.0
	add_child(_zz)
	scale = Vector2(-1.0 if facing_left else 1.0, 1.0)

## Show a rescued cat in the arms for a few seconds.
func carry(cat_seed: int) -> void:
	if _sprites.is_empty():
		return
	if _carried:
		_carried.queue_free()
	_carried = Cat.new()
	_carried.cat_seed = cat_seed
	_carried.pixel_scale = 1.7
	_carried.play("sit")
	_carried.mood = "calm"
	var rig: Dictionary = RIGS[kind]
	_carried.position = rig["hand"] - rig["pivots"]["arm_front"] + Vector2(-6, 6)
	_sprites["arm_front"].add_child(_carried)
	_carry_left = CARRY_SECONDS
	state = "carry"
	_carry_left = CARRY_SECONDS

func carrying() -> bool:
	return _carry_left > 0.0

func _process(delta: float) -> void:
	if _sprites.is_empty():
		return
	_t += delta
	var k := pixel_scale / PX_PER_UNIT
	var rig: Dictionary = RIGS[kind]
	var leg_len: float = (rig["ground"] - rig["pivots"]["leg_back"].y) * k
	for part in PARTS:
		var s: Sprite2D = _sprites[part]
		s.rotation = 0.0
		s.position = _base[part]
		s.scale = Vector2.ONE * k
	_rig.rotation = 0.0
	_rig.position = Vector2.ZERO
	_hammer.visible = false
	_zz.visible = false
	var upper := ["body", "arm_back", "arm_front", "head"]
	if _carry_left > 0.0:
		_carry_left -= delta
		if _carry_left <= 0.0:
			if _carried:
				_carried.queue_free()
				_carried = null
			state = "idle"
	match state:
		"idle":
			var b := sin(_t * 1.6)
			_shift(upper, Vector2(0, b * 0.8 * k))
			_rot("arm_back", b * 0.03)
			_rot("arm_front", -b * 0.03)
		"walk":
			var sw := sin(_t * 9.0)
			_rot("leg_back", sw * 0.45)
			_rot("leg_front", -sw * 0.45)
			_rot("arm_back", -sw * 0.35)
			_rot("arm_front", sw * 0.35)
			_shift(upper, Vector2(0, -absf(cos(_t * 9.0)) * 2.5 * k))
		"work":
			_hammer.visible = true
			var ph := (sin(_t * 6.0) + 1.0) * 0.5
			_rot("arm_front", lerpf(-1.7, 0.4, smoothstep(0.0, 1.0, ph)))
			_rot("arm_back", 0.25)
			_rot("body", 0.10)
			_rot("head", 0.08)
		"care":
			_crouch(leg_len)
			_rot("arm_front", -0.8 + 0.35 * sin(_t * 3.0))
			_rot("head", 0.15)
			_heart(delta, k)
		"observe":
			_crouch(leg_len)
			_rot("arm_front", -0.3)
			_rot("head", 0.12 * sin(_t * 0.8))
		"eat":
			_rot("arm_front", -2.1 + 0.25 * sin(_t * 4.0))
			_shift(["head"], Vector2(0, sin(_t * 8.0) * 0.6 * k))
		"sleep":
			_rig.rotation = PI / 2.0
			_rig.position = Vector2(0, -28.0 * k)
			_zz.visible = true
			_zz.position = Vector2(215.0 * k, -70.0 * k - 6.0 * absf(sin(_t * 1.2)))
			_zz.modulate.a = 0.5 + 0.5 * absf(sin(_t * 1.2))
		"carry":
			_rot("arm_front", -1.5)
			_rot("arm_back", -1.3)
			var b := sin(_t * 1.6)
			_shift(upper, Vector2(0, b * 0.8 * k))

func _rot(part: String, r: float) -> void:
	_sprites[part].rotation = r

func _shift(parts: Array, v: Vector2) -> void:
	for part in parts:
		_sprites[part].position += v

## Bend the knees: legs shorten from the hip, feet stay planted, everything
## above comes down with the hips.
func _crouch(leg_len: float) -> void:
	var k := pixel_scale / PX_PER_UNIT
	var drop := leg_len * 0.45
	for leg in ["leg_back", "leg_front"]:
		_sprites[leg].scale = Vector2(k, k * 0.55)
		_sprites[leg].position += Vector2(0, drop)
	_shift(["body", "arm_back", "arm_front", "head"], Vector2(0, drop))
	_rot("leg_back", -0.12)
	_rot("leg_front", 0.12)

func _heart(delta: float, k: float) -> void:
	_heart_timer -= delta
	if _heart_timer > 0.0:
		return
	_heart_timer = 1.1
	var h := Sprite2D.new()
	h.texture = load(DIR + "heart.svg")
	h.scale = Vector2.ONE * k * 1.2
	h.position = Vector2(34.0 * k, -150.0 * k)
	add_child(h)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(h, "position", h.position + Vector2(10.0 * k, -50.0 * k), 1.2)
	tw.tween_property(h, "modulate:a", 0.0, 1.2).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(h.queue_free)
