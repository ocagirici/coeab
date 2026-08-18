## Bakes a cat into a spritesheet PNG + a ready-to-use SpriteFrames resource.
## MIT licensed. Run it from an @tool script, an editor plugin, or at runtime.
##
##   var baker := preload("res://addons/cat_generator/cat_spritesheet.gd").new()
##   baker.bake_to_file(20260812, "calm", "res://art/cat_20260812.png")
##   # or, straight into an AnimatedSprite2D:
##   $AnimatedSprite2D.sprite_frames = baker.bake_sprite_frames(20260812, "calm")
##
## Rows are actions in CatEngine.ACTIONS order, columns are frames.
class_name CatSpritesheet
extends RefCounted

const Engine_ := preload("res://addons/cat_generator/cat_engine.gd")

var cell: int = 96
var frames: int = 8
var fps: float = 12.0
## Pixels per cat unit. Leave at 0 to measure the cat's real silhouette and fit it
## to the cell — a long tail can make a cat 1.6x wider than its body, so a fixed
## factor clips. Set it only if you need a guaranteed pixels-per-unit across cats.
var unit_scale: float = 0.0
## Fraction of the cell left as padding when auto-fitting.
var fit_margin: float = 0.9

## Renders every action into one Image (columns = frames, rows = actions).
func bake_image(cat_seed: int, mood: String = "calm") -> Image:
	var g := Engine_.make_genome(cat_seed)
	var actions: Array = Engine_.ACTIONS
	var vp := SubViewport.new()
	vp.size = Vector2i(cell * frames, cell * actions.size())
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# one scale for the whole sheet, measured from the union silhouette
	var fit := Engine_.fit_box(g, actions, mood, frames, Vector2(cell, cell), fit_margin)
	var painter := _Painter.new()
	painter.setup(g, mood, actions, cell, frames,
		unit_scale if unit_scale > 0.0 else fit["scale"], fit["origin"])
	vp.add_child(painter)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(vp)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img

func bake_to_file(cat_seed: int, mood: String, path: String) -> Error:
	var img := await bake_image(cat_seed, mood)
	return img.save_png(path)

## Builds a SpriteFrames with one animation per action, ready for AnimatedSprite2D.
func bake_sprite_frames(cat_seed: int, mood: String = "calm") -> SpriteFrames:
	var img := await bake_image(cat_seed, mood)
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	var actions: Array = Engine_.ACTIONS
	for row in actions.size():
		var name: String = actions[row]
		sf.add_animation(name)
		sf.set_animation_speed(name, fps)
		sf.set_animation_loop(name, name != "jump" and name != "fall")
		for col in frames:
			var cut := img.get_region(Rect2i(col * cell, row * cell, cell, cell))
			sf.add_frame(name, ImageTexture.create_from_image(cut))
	return sf

## Frame metadata, matching the .json the web tool exports.
func manifest(cat_seed: int, mood: String = "calm") -> Dictionary:
	var actions: Array = Engine_.ACTIONS
	var anims: Array = []
	for row in actions.size():
		anims.append({
			"name": actions[row], "row": row, "frames": frames,
			"loop": actions[row] != "jump" and actions[row] != "fall",
			"seconds": Engine_.DURATION[actions[row]],
		})
	return {
		"format": "cat-forge-sheet/1", "seed": cat_seed, "mood": mood,
		"cell": cell, "frames": frames, "fps": fps,
		"columns": frames, "rows": actions.size(), "animations": anims,
	}

class _Painter extends Node2D:
	const Engine_ := preload("res://addons/cat_generator/cat_engine.gd")
	var _g: Dictionary
	var _mood: String
	var _actions: Array
	var _cell: int
	var _frames: int
	var _scale: float
	var _origin: Vector2

	func setup(g: Dictionary, mood: String, actions: Array, cell: int, frames: int, sc: float, origin: Vector2) -> void:
		_g = g; _mood = mood; _actions = actions
		_cell = cell; _frames = frames; _scale = sc; _origin = origin

	func _draw() -> void:
		for row in _actions.size():
			for col in _frames:
				var origin := Vector2(col * _cell, row * _cell) + _origin
				draw_set_transform(origin, 0.0, Vector2(_scale, _scale))
				Engine_.draw_shapes(self, Engine_.build_shapes(_g, _actions[row], _mood, float(col) / float(_frames)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
