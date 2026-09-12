## A world item drawn from a plain SVG in res://art/props/.
##
## Props are authored at PX_PER_UNIT pixels per cat unit (a standing adult cat is
## ~44 units tall) with GROUND_PAD_PX of shadow room below the ground line, so a
## Prop's origin lands on the ground line exactly like Cat's feet — put cats and
## props under one Y-sorted parent and they overlap correctly.
##
##   var bowl := Prop.new()
##   bowl.kind = "bowl"            # res://art/props/bowl.svg
##   bowl.pixel_scale = 2.2        # same value you give your cats
##   bowl.position = cat.position + Vector2(90, 0)
##   add_child(bowl)
##
## For a build-mode placement preview, flip `blueprint` on: the prop turns into a
## translucent blue ghost until you flip it back off.
class_name Prop
extends Sprite2D

const PX_PER_UNIT := 4.0
const GROUND_PAD_PX := 12.0
const DIR := "res://art/props/"

## Everyday cat stuff.
const HOME_KINDS := ["bed", "box", "post", "plant", "bowl", "yarn", "fish", "mouse"]
## Building, crafting and camp gear.
const BUILD_KINDS := [
	"tent", "frame", "fence", "workbench", "sawhorse", "anvil", "campfire",
	"logs", "planks", "stones", "bricks", "barrel", "crate", "wheelbarrow",
	"signpost", "toolbox", "bucket",
]
## Places cats hide after the disaster, each wrecked (`_ruined`) and repaired, plus
## the rescuers' shelter. Wrecked/repaired pairs share a footprint, so swapping
## `kind` in place is the whole rebuild animation you need.
const BUILDING_KINDS := [
	"shelter", "house_ruined", "house", "shop_ruined", "shop", "barn_ruined", "barn",
	"flats_ruined", "flats", "car_wrecked", "rubble",
]
## The two protagonists, East and Bool.
const PEOPLE_KINDS := ["person_east", "person_bool"]
## Every SVG in res://art/props/.
const KINDS := HOME_KINDS + BUILD_KINDS + BUILDING_KINDS + PEOPLE_KINDS
const RUINED_SUFFIX := "_ruined"

const BLUEPRINT_TINT := Color(0.55, 0.8, 1.0, 0.55)

## File name (without .svg) under res://art/props/.
@export var kind: String = "bowl":
	set(value):
		kind = value
		_apply()

## Pixels per cat unit — match the cats it shares a scene with.
@export var pixel_scale: float = 2.0:
	set(value):
		pixel_scale = value
		_apply()

## Ghost tint for "where will this go?" previews in build mode.
@export var blueprint: bool = false:
	set(value):
		blueprint = value
		modulate = BLUEPRINT_TINT if blueprint else Color.WHITE

func _ready() -> void:
	_apply()

func _apply() -> void:
	centered = false
	if kind != "":
		var path := DIR + kind + ".svg"
		if ResourceLoader.exists(path):
			texture = load(path)
		else:
			push_warning("Prop: no such prop '%s' (%s)" % [kind, path])
			texture = null
	if texture:
		var sz := texture.get_size()
		offset = Vector2(-sz.x * 0.5, -(sz.y - GROUND_PAD_PX))
	scale = Vector2.ONE * (pixel_scale / PX_PER_UNIT)

## True while this prop is showing its wrecked state.
func is_ruined() -> bool:
	return kind.ends_with(RUINED_SUFFIX)

## Swap a wrecked building for its repaired twin. No-op for anything else.
func repair() -> void:
	if is_ruined():
		kind = kind.trim_suffix(RUINED_SUFFIX)

## Swap a building for its wrecked twin, if one exists in res://art/props/.
func ruin() -> void:
	if not is_ruined() and ResourceLoader.exists(DIR + kind + RUINED_SUFFIX + ".svg"):
		kind = kind + RUINED_SUFFIX

## Footprint on the ground, in pixels — handy for spacing props apart.
func ground_width() -> float:
	return texture.get_size().x * scale.x if texture else 0.0

## Height above the ground line, in pixels.
func ground_height() -> float:
	return (texture.get_size().y - GROUND_PAD_PX) * scale.y if texture else 0.0
