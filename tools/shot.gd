## Dev helper: renders a scene for a few frames and saves a PNG.
##   godot --path . -s res://tools/shot.gd -- <output.png> [res://scene.tscn] [repaired|demo]
## The scene defaults to the cat demo. A third argument of "repaired" calls
## set_repaired(true) on the scene (the street demo), "demo" calls demo_state()
## (the game: a day of play, a cat selected).
extends SceneTree

func _init() -> void:
	var out := "user://shot.png"
	var scene_path := "res://addons/cat_generator/demo/cat_demo.tscn"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		scene_path = args[1]
	var scene: Node = load(scene_path).instantiate()
	root.add_child(scene)
	await process_frame   # let the scene's _ready run before poking it
	if args.size() > 2 and args[2] == "repaired" and scene.has_method("set_repaired"):
		scene.set_repaired(true)
	if args.size() > 2 and args[2] == "demo" and scene.has_method("demo_state"):
		scene.demo_state()
	for i in 20:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	print("saved ", out, " ", img.save_png(out))
	quit()
