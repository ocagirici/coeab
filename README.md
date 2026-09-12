# Cat Forge

The cat engine, art and game systems behind **The Cats of East and Bool**.

A procedural 2D cat generator: one seed in, an animated cat out. No sprite
assets — every cat is drawn from a genome as flat shapes, so you get unlimited
variety at ~15 KB of code, and you can still bake spritesheets when you want
plain textures.

MIT licensed. Use it, modify it, ship it, sell the game.

---

## What's in the box

| File | What it is |
| --- | --- |
| `addons/cat_generator/cat_engine.gd` | The whole algorithm: genome → pose → shape list. Static functions, no scene tree. |
| `addons/cat_generator/cat.gd` | `Cat`, a Node2D that draws and animates itself. |
| `addons/cat_generator/cat_spritesheet.gd` | Bakes a cat to a PNG spritesheet or a `SpriteFrames`. |
| `addons/cat_generator/demo/` | A runnable demo scene — a row of cats cycling every action. |
| `addons/cat_generator/plugin.cfg` | Addon manifest, so it appears under Project Settings → Plugins. |
| `web/cat_engine.js` | The same engine in JavaScript — an ES module, no dependencies. |

## Install

Copy the `addons/` folder into your project root, so the scripts land at
`res://addons/cat_generator/`. That's it — `Cat`, `CatEngine` and
`CatSpritesheet` register themselves through `class_name`, so they're available
everywhere with no autoload and no build step.

Optionally enable **Cat Forge** under Project Settings → Plugins; the plugin does
nothing at runtime, it just gives the addon a home in the editor list.

To see it working, open `res://addons/cat_generator/demo/cat_demo.tscn` and press
Play: five random cats cycling through all thirteen actions, one mood each. Click
a cat to reroll it.

If you move the folder elsewhere, fix the `preload("res://addons/cat_generator/…")`
paths at the top of `cat.gd`, `cat_spritesheet.gd` and the demo.

## Quick start

```gdscript
var cat := Cat.new()
cat.cat_seed = 20260812      # any 32-bit int; same seed = same cat, forever
cat.pixel_scale = 2.0        # a standing cat is ~40 units tall
cat.mood = "happy"
cat.play("walk")
add_child(cat)
```

Drive it from your own game state:

```gdscript
func _physics_process(_d):
    var speed := velocity.length()
    cat.facing_left = velocity.x < 0.0
    if not is_on_floor():      cat.play("jump" if velocity.y < 0 else "fall")
    elif speed > 120.0:        cat.play("run")
    elif speed > 5.0:          cat.play("walk")
    else:                      cat.play("idle")
    cat.set_mood("afraid" if player_is_chasing else "calm")
```

`play()` only restarts the cycle when the action actually changes, so calling it
every frame is fine.

## Actions

`idle · walk · run · jump · sleep · scratch · beg · sit · groom · petme · stretch · eat · fall`

Each has a natural loop length in `CatEngine.DURATION` (seconds). `jump` and
`fall` are one-shots that loop unless you stop them (`petme` is the arched-back
"pet me now" cycle — a good idle to swap in when the player is nearby) — listen for
`action_finished` if you want to hand control back:

```gdscript
cat.action_finished.connect(func(a): if a == "jump": cat.play("idle"))
```

To sync a walk cycle to real movement instead of a clock, set `progress`
yourself and leave `playing = false`.

## Moods

`calm · happy · angry · afraid · alert · sleepy`

Moods layer on top of whatever action is playing — they retarget the tail, ears,
pupils, posture and fur:

- **happy** — tail straight up with a quivering hook, ears forward, soft eyes
- **angry** — fur puffed out, hackles raised, ears flat, pupils to slits, back arched, tail lashing
- **afraid** — crouched low, puffed, tail curled under the body, pupils blown wide
- **alert** — ears pricked, head up, tail up with a curved tip
- **sleepy** — half-lidded eyes, head sinking, slow tail

Moods can widen eyes an action left open, but never re-open eyes the action shut —
a sleeping or grooming cat stays that way whatever its mood.

## Face overrides

For moment-to-moment control the game decides itself — saucer eyes on a spooked
cat, zoomies, a forced blink — `Cat` exposes tweenable properties layered on top of
action and mood (they always win):

```gdscript
cat.eye_scale = 1.8            # whole-eye size, 1.0 = genome; ~1.6+ reads as saucer eyes
cat.pupil_scale = 2.0          # dilate (>1) or slit (<1) on top of the mood
cat.eye_open = 0.0             # 0..1 forces the lids; -1 hands them back to action/mood
cat.mouth_open = 0.6           # same, for the mouth
create_tween().tween_property(cat, "eye_scale", 1.0, 0.25)
```

Anything else in `CatEngine.OVERRIDE_SET` (`ear_rot`, `ear_flat`, `puff`, `hackle`,
`head_tilt`, `tongue`) goes through `cat.extra_overrides = {...}`. If you drive the
engine directly, the same Dictionary is the optional last argument of
`CatEngine.pose()` / `build_shapes()` (camelCase keys in JS: `eyeScale`,
`pupilScale`, `eyeOpen`, …).

## Genome

`Cat.get_genome()` returns a plain Dictionary you can serialise with
`JSON.stringify()` or hand-edit:

```
base / dark / light / belly / accent   Color palette (derived from hsl_base)
hsl_base [h, s, l]                     the source coat colour — edit, then refresh()
pattern                                solid | tabby | tuxedo | calico | points | bicolor
pattern_count, pattern_strength        stripe count and how strongly markings show
eye { color, color2, hetero, shape, size, pupil }
                                       shape: round | almond | wide; pupil 0..1 slit→saucer
ear { shape, size, tuft, notch }       shape: pointed | rounded | tufted | folded
head { shape, size, cheek }            shape: round | wedge | broad
tail { type, length, fluff }           type: long | plume | kinked — silhouette only;
                                       length is set entirely by `length`
body { build, size, fur, legs }        build 0 = lithe, 1 = stocky; fur = coat length;
                                       legs = leg-length multiplier (~0.86–1.14)
whisker, collar { type, color }
```

After changing `hsl_base` or `pattern`, call `cat.refresh()` so the derived
palette is rebuilt.

Leg length is also a live property, separate from the genome value — tween it at
runtime for a crouch, or turn a cat into a kitten:

```gdscript
cat.leg_length = 0.75                    # stubby
create_tween().tween_property(cat, "leg_length", 1.0, 0.4)
```

The rig re-solves from it each frame, so paws stay planted at any length.

Breeding two cats is just averaging or picking fields between two genomes —
there's no hidden state.

## Spritesheets

Runtime drawing costs ~90 draw calls per cat. That's nothing for a handful of
cats; for a crowd, bake:

```gdscript
var baker := CatSpritesheet.new()
baker.cell = 96
baker.frames = 8
$AnimatedSprite2D.sprite_frames = await baker.bake_sprite_frames(20260812, "calm")
# or
await baker.bake_to_file(20260812, "calm", "res://art/cat_20260812.png")
```

The sheet is one row per action (in `CatEngine.ACTIONS` order) and `frames`
columns. Note that mood is baked in — bake one sheet per mood you need, or bake
only the moods that actually change silhouette (`calm`, `angry`, `afraid`).

The web tool exports the same layout, plus a `.json` manifest with row indices,
loop flags and durations.

## The game

`res://game/game.tscn` (the main scene) is the playable shelter: press Play.
The world model is `ShelterSim` in `res://game/shelter_sim.gd` — no scene tree,
so `tools/sim_test.gd` runs it headless:

```
godot --path . --headless -s res://tools/sim_test.gd
godot --path . -s res://tools/click_test.gd      # clicks rooms and cats through the input pipeline
```

**Loop.** The two protagonists, East and Bool, bring cats home from the ruins (Rescue),
gather scrap (Scavenge), dig out and build rooms, and pet the cats (Care). Scrap
buys items into rooms and pays for rooms. Every morning happy cats bring in a
little scrap of community support. The score that matters is happiness.

**Cat needs.** Food and water are lethal: at zero, health drains and the cat
dies in a couple of days. Sleep, scratching, play, affection, litter, warmth and
safety only feed mood; a cat whose mood stays low for half a day becomes
depressed (it stops playing, eats less, slowly loses health) and recovers once
things improve. Cats pick the most pressing need that something in the shelter
can actually serve.

**Items and tiers.** Every item serves needs by an amount (`Catalog.ITEMS`).
Comfy items give 1.6x and luxury 2.4x, at 2.5x and 6x the price; both need a
workshop, luxury also six rescued cats. Rooms add a bonus to matching needs
(`Catalog.ROOMS`): a scratching post in the lounge does more than one in the
corridor.

**Discovery.** Each cat secretly loves two things, hates one and fears one —
items, or events like storms, the dark, crowds, building noise, being petted or
carried. Whenever the cat experiences the thing there is a chance the reaction is
understood and shown on its card; while a rescuer is Observing it, every reaction
is understood. Loved things lift mood, hated ones sink it, feared ones scare the
cat into hiding.

**Cats about the place.** Cats walk to whatever they use (via the stairs
column between floors), wander into other rooms when content, get the zoomies
when happy, jump into play, and go and ask whichever rescuer is home for a
cuddle when they need affection. Pet on a cat's card sends a free rescuer over.

**Rescuers' needs.** Food, sleep, energy and morale. Low needs make them slower,
never dead; they eat and sleep on their own when idle, and pet lonely cats.

**Controls.** Click a room, a cat, or East / Bool to select. With a rescuer
selected, right-click a room to send them there, a cat to go and pet it, or
earth to dig it out. The mouse wheel zooms toward the cursor (Fallout Shelter
style), dragging pans, and the − / + / fit buttons or keys do the same; the view
starts close on the entrance. Space pauses, 1 / 2 / 3 set the speed, R sends a
free rescuer out.

## World props

`res://art/props/` holds a set of plain SVGs drawn in the same flat, no-outline
style as the cats. Each is authored at **4 px per cat unit** with the ground line
12 px above the bottom edge (that strip is shadow room), so a `Prop` node
(`res://props/prop.gd`) puts its origin on the ground line exactly like `Cat` does:

| Group | Kinds |
| --- | --- |
| `Prop.HOME_KINDS` | bed · box · post · plant · bowl · yarn · fish · mouse |
| `Prop.BUILD_KINDS` | tent · frame · fence · workbench · sawhorse · anvil · campfire · logs · planks · stones · bricks · barrel · crate · wheelbarrow · signpost · toolbox · bucket |
| `Prop.BUILDING_KINDS` | shelter · house_ruined / house · shop_ruined / shop · barn_ruined / barn · flats_ruined / flats · car_wrecked · rubble |

`frame` is a wall under construction (timber frame, half planked, ladder), the
natural "being built" stage before a finished building. Buildings are the places
cats hide after the disaster: each comes wrecked (`*_ruined`) and repaired on the
same footprint, so `prop.repair()` / `prop.ruin()` swap them in place —
`shelter` is the rescuers' base and only exists repaired. Building doors are ~50
units tall, so a house is about two cats high.

```gdscript
var bowl := Prop.new()
bowl.kind = "bowl"            # res://art/props/bowl.svg
bowl.pixel_scale = 2.2        # same value as your cats
bowl.position = cat.position + Vector2(90, 0)
add_child(bowl)

bowl.blueprint = true         # translucent blue ghost for build-mode placement
```

Put cats and props under one parent with **Y Sort** enabled and they overlap
correctly. `res://props/prop_gallery.tscn` shows every prop with its name — run
it as the current scene (F6) and scroll with the wheel or arrow keys.
`res://props/street_demo.tscn` is a wrecked street with cats hiding around the
buildings; press **R** to rebuild everything and again to wreck it.
`res://props/shelter_demo.tscn` stacks the room tiles into a cutaway base.
`res://props/people_demo.tscn` shows East and Bool in every animation state.

## East and Bool

The rescuers are animated by `Person` (`res://props/person.gd`), a procedural
rig over part SVGs that `tools/make_people.py` splits out of the two figure
drawings into `res://art/props/people/`: legs pivot at the hips, arms at the
shoulders, head at the neck. States: idle (breathing), walk, work (hammering),
care (crouched cuddle with hearts), observe, eat, sleep (lying down, z's) and
carry (a rescued cat in the arms, for a few seconds after a rescue). Edit a
rescuer's drawing, re-run the script, and the rig picks it up.

## Rooms

`res://art/rooms/` holds cutaway room tiles in the Fallout Shelter style,
generated by `tools/make_rooms.py` from a shared frame plus the prop drawings,
so furniture stays at cat scale. A cell is 128 x 80 cat units (512 x 320 px);
`workshop` is two cells wide, `rock` is unexcavated earth and `construction` a
dug-out shell. `Room` (`res://props/room.gd`) snaps a tile to a grid cell and
`floor_position(u)` gives a point on its floor for a cat to stand on.

To add a prop, draw it in Inkscape at that scale (fills only, a 20 % black
ground-shadow ellipse, colours from the coat palette), save as Plain SVG into
`res://art/props/`, add the name to `Prop.KINDS`, and use it as `kind`.

`tools/shot.gd` renders a scene (the demo by default) to a PNG from the command line:

```
godot --path . -s res://tools/shot.gd -- C:/somewhere/shot.png [res://props/street_demo.tscn] [repaired]
```

## How it works

1. **Genome** — `make_genome(seed)` runs a xorshift32 PRNG through a fixed draw
   order. Deterministic and identical in GDScript and JavaScript, so a seed you
   like in the web tool is the same cat in your game.
2. **Pose** — an action sets the torso, four legs, neck, tail chain and face
   parameters for a normalised time `t` (0..1); the mood then edits that pose.
3. **Shapes** — the pose is flattened into ~90 ellipses, polygons and polylines
   in draw order. `draw_shapes()` just paints them; swap in your own renderer if
   you'd rather emit `Line2D`/`Polygon2D` nodes or mesh data.

Everything is in cat units: feet at `y = 0`, facing `+x`, a standing adult about
44 tall and 58 wide. `pixel_scale` converts to pixels.

**The limbs** are three-segment and anatomically ordered, because cats are
digitigrade — they stand on their toes with a long, near-vertical
metatarsus/metacarpus. Hind: hip → stifle (bends *forward*) → hock (bends
*backward*) → paw; that hock is what gives the hind leg its zigzag. Front:
shoulder → elbow (bends *backward*) → carpus → paw, and because the foreleg's
bones are only ~10% longer than the drop it reads as a near-straight column.
Bone lengths are constants derived from the standing anchor height, so a limb
never stretches when its paw moves; `_ik()` solves hip→hock and the pastern is
appended vertically under the paw.

## Tweaking the look

The art style is intentionally simple so it's easy to overrule. Useful edits, all
in `cat_engine.gd`:

- `_dims()` — global proportions (torso length, height, leg length, head size)
- `build_shapes()` — draw order and every shape; delete the whisker block, add an
  outline pass, change the eye construction
- `_apply_action()` — timing and posing of each action
- `_apply_mood()` — what each emotion does to the rig

If you change the art, change `web/cat_engine.js` to match (or don't — the JS copy
is only the preview tool; the GDScript file is the source of truth for your game).

## The JavaScript copy

`web/cat_engine.js` is a line-for-line twin of `cat_engine.gd` — same xorshift32
PRNG, same draw order, same numbers — so a seed you like in the browser is the same
cat in Godot. Use it if you want a web build, a level editor, or a cat picker on
your game's website:

```js
import { makeGenome, drawCat, ACTIONS, MOODS } from "./cat_engine.js";

const cat = makeGenome(20260812);
const ctx = document.querySelector("canvas").getContext("2d");

let t = 0;
(function frame() {
  t = (t + 1 / 60 / 2.6) % 1;             // 2.6s = idle's loop length
  ctx.clearRect(0, 0, 400, 400);
  drawCat(ctx, cat, "idle", "happy", t, 200, 340, 4, false);  // x, y, scale, flip
  requestAnimationFrame(frame);
})();
```

It also exports `buildShapes(genome, action, mood, t)` if you'd rather render the
shape list yourself (SVG, WebGL, a different engine), and `refreshPalette(genome)`
after you edit `hslBase` or `pattern`. Field names are camelCase there
(`hslBase`, `patternCount`, `body.legs`) against GDScript's snake_case.

## Licence

MIT. See `LICENSE`.
