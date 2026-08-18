## A procedurally drawn, procedurally animated cat.
## MIT licensed. Add as a child node, set `cat_seed`, call play() / set_mood().
##
##   var cat := preload("res://addons/cat_generator/cat.gd").new()
##   cat.cat_seed = 20260812
##   cat.mood = "angry"
##   cat.play("run")
##   add_child(cat)
##
## The node draws itself every frame (no textures). One cat is ~90 draw calls;
## for crowds bake a spritesheet with cat_spritesheet.gd instead.
@tool
class_name Cat
extends Node2D

signal action_finished(action: String)

const Engine_ := preload("res://addons/cat_generator/cat_engine.gd")

## Any 32-bit integer. The same seed always produces the same cat.
@export var cat_seed: int = 20260812:
	set(value):
		cat_seed = value
		_genome = Engine_.make_genome(cat_seed)
		_base_legs = _genome["body"]["legs"]
		_genome["body"]["legs"] = _base_legs * leg_length
		queue_redraw()

@export_enum("idle", "walk", "run", "jump", "sleep", "scratch", "beg", "sit", "groom", "petme", "stretch", "eat", "fall")
var action: String = "idle":
	set(value):
		if action != value:
			action = value
			_t = 0.0
		queue_redraw()

@export_enum("calm", "happy", "angry", "afraid", "alert", "sleepy")
var mood: String = "calm":
	set(value):
		mood = value
		queue_redraw()

## Pixels per cat unit. A standing cat is roughly 40 units tall, 55 wide.
@export var pixel_scale: float = 2.0:
	set(value):
		pixel_scale = value
		queue_redraw()

@export var facing_left: bool = false:
	set(value):
		facing_left = value
		queue_redraw()

## Live leg-length multiplier (1.0 = the genome's own value). Animatable — tween it
## for a crouch, or drop it for a kitten. Does not touch the rest of the genome.
@export_range(0.6, 1.5, 0.01) var leg_length: float = 1.0:
	set(value):
		leg_length = value
		if not _genome.is_empty():
			_genome["body"]["legs"] = _base_legs * value
		queue_redraw()

@export var speed_scale: float = 1.0
@export var playing: bool = true

var _genome: Dictionary = {}
var _base_legs: float = 1.0
var _t: float = 0.0

func _ready() -> void:
	if _genome.is_empty():
		_genome = Engine_.make_genome(cat_seed)

func _process(delta: float) -> void:
	if not playing:
		return
	var dur: float = Engine_.DURATION.get(action, 2.0)
	var prev := _t
	_t += (delta * speed_scale) / dur
	if _t >= 1.0:
		_t = fposmod(_t, 1.0)
		if prev < 1.0:
			action_finished.emit(action)
	queue_redraw()

func _draw() -> void:
	if _genome.is_empty():
		_genome = Engine_.make_genome(cat_seed)
	var sx := -pixel_scale if facing_left else pixel_scale
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, pixel_scale))
	Engine_.draw_shapes(self, Engine_.build_shapes(_genome, action, mood, _t))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ------------------------------------------------------------------- api ----

## Switch action, restarting its cycle. Extra: pass `at` to start mid-cycle.
func play(new_action: String, at: float = 0.0) -> void:
	action = new_action
	_t = clampf(at, 0.0, 1.0)
	playing = true
	queue_redraw()

func set_mood(new_mood: String) -> void:
	mood = new_mood

## 0..1 through the current action's cycle. Set it yourself to drive the cat
## from your own clock (e.g. tie `walk` to actual movement speed).
var progress: float:
	get: return _t
	set(value):
		_t = fposmod(value, 1.0)
		queue_redraw()

## Reroll into a brand new random cat and return the seed used.
func randomize_cat() -> int:
	cat_seed = randi()
	return cat_seed

## The raw genome Dictionary — serialise it with JSON.stringify(), or edit
## fields directly (call refresh() afterwards if you touch hsl_base/pattern).
func get_genome() -> Dictionary:
	return _genome

func set_genome(g: Dictionary) -> void:
	_genome = g
	_base_legs = g["body"].get("legs", 1.0)
	queue_redraw()

func refresh() -> void:
	Engine_.refresh_palette(_genome)
	queue_redraw()

## Convenience: the cat's generated name and coat, e.g. "Pepper the Ginger".
func describe() -> String:
	if _genome.is_empty():
		return ""
	return "%s the %s %s" % [_genome["name"], _genome["coat_name"], Engine_.PATTERNS[_genome["pattern"]]]
