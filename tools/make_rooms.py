"""Generates the shelter room tiles in art/rooms/ (Fallout Shelter style cutaways).

Every tile is CELL_W x CELL_H px per cell (4 px = 1 cat unit), drawn with the
same structural frame, and furnished by embedding the prop SVGs from art/props/
so furniture and cats stay at one scale. Re-run after editing a prop:

    python tools/make_rooms.py

Each room is described in two coordinate spaces: `abs` items are in tile pixels
(ceiling lights, cords, pipes, wall bands), `body` items are in "floor space"
where the floor line is y = 240 and x starts at the left wall — the body is
shifted so it sits on the tile's real floor.
"""
import os
import random
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROPS = os.path.join(ROOT, "art", "props")
OUT = os.path.join(ROOT, "art", "rooms")

CELL_W, CELL_H = 512, 320         # 128 x 80 cat units
WALL, CEIL, FLOOR = 12, 12, 16
FLOOR_Y = CELL_H - FLOOR          # 304: cats stand here
BODY_FLOOR = 240                  # floor line inside body space
BODY_DX, BODY_DY = 32, FLOOR_Y - BODY_FLOOR
FRAME = "#3c434c"
FRAME_LIGHT = "#677483"
## Furniture is drawn smaller than the cats' own scale so that, with cats at
## about a quarter of the room, a scratching post is still taller than a cat.
PROP_SCALE = 0.7


# --------------------------------------------------------------- helpers ----
def rect(x, y, w, h, fill, op=None, extra=""):
    o = f' fill-opacity="{op}"' if op is not None else ""
    return f'<path d="M {x} {y} L {x + w} {y} L {x + w} {y + h} L {x} {y + h} Z" fill="{fill}"{o}{extra}/>'


def ell(cx, cy, rx, ry, fill, op=None):
    o = f' fill-opacity="{op}"' if op is not None else ""
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}"{o}/>'


def circ(cx, cy, r, fill, op=None):
    o = f' fill-opacity="{op}"' if op is not None else ""
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}"{o}/>'


def path(d, fill="none", stroke=None, w=None, op=None, cap="round", dash=None):
    s = f'<path d="{d}" fill="{fill}"'
    if stroke:
        s += f' stroke="{stroke}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"'
        if op is not None:
            s += f' stroke-opacity="{op}"'
        if dash:
            s += f' stroke-dasharray="{dash}"'
    elif op is not None:
        s += f' fill-opacity="{op}"'
    return s + "/>"


_prop_cache = {}


def prop(name, x, ground=BODY_FLOOR, s=1.0, flip=False):
    """Embed art/props/<name>.svg (body space) with its ground line at `ground`."""
    if name not in _prop_cache:
        with open(os.path.join(PROPS, name + ".svg"), encoding="utf-8") as f:
            src = f.read()
        w = float(re.search(r'<svg[^>]*\swidth="([\d.]+)"', src).group(1))
        h = float(re.search(r'<svg[^>]*\sheight="([\d.]+)"', src).group(1))
        inner = src[src.index(">", src.index("<svg")) + 1:src.rindex("</svg>")]
        inner = re.sub(r"<!--.*?-->", "", inner, flags=re.S).strip()
        _prop_cache[name] = (w, h, inner)
    w, h, inner = _prop_cache[name]
    s *= PROP_SCALE
    ty = ground - (h - 12) * s
    if flip:
        t = f"translate({x + w * s:.1f},{ty:.1f}) scale({-s},{s})"
    else:
        t = f"translate({x},{ty:.1f}) scale({s})"
    return f'<g transform="{t}">\n{inner}\n</g>'


def paw(cx, cy, r, fill):
    return "\n".join([
        ell(cx, cy + r * 0.2, r, r * 0.8, fill),
        circ(cx - r * 1.4, cy - r * 0.6, r * 0.45, fill),
        circ(cx - r * 0.55, cy - r * 1.3, r * 0.45, fill),
        circ(cx + r * 0.55, cy - r * 1.3, r * 0.45, fill),
        circ(cx + r * 1.4, cy - r * 0.6, r * 0.45, fill),
    ])


def light(cx, w=80, color="#f0b64a"):
    return "\n".join([rect(cx - w / 2, CEIL, w, 6, color), rect(cx - w / 2 + 3, CEIL + 6, w - 6, 2, "#ffffff", 0.5)])


def glow(cx, w=100, color="#f0b64a", op=0.12):
    return ell(cx, CEIL + 10, w, 60, color, op)


def cord(x, y_end, color="#3c434c", w=2):
    return path(f"M {x} {CEIL} L {x} {y_end}", stroke=color, w=w)


def frame(cells=1, ceiling_gap=None):
    """Structural walls, drawn last. ceiling_gap=(x0, x1) leaves an opening."""
    w = CELL_W * cells
    items = [
        rect(0, 0, WALL, CELL_H, FRAME), rect(w - WALL, 0, WALL, CELL_H, FRAME),
        rect(0, FLOOR_Y, w, FLOOR, FRAME), rect(0, FLOOR_Y, w, 3, FRAME_LIGHT),
    ]
    if ceiling_gap:
        items += [rect(0, 0, ceiling_gap[0], CEIL, FRAME), rect(ceiling_gap[1], 0, w - ceiling_gap[1], CEIL, FRAME)]
    else:
        items.append(rect(0, 0, w, CEIL, FRAME))
    for y in range(28, CELL_H - 20, 32):            # rivets on the side walls
        items += [circ(6, y, 2, FRAME_LIGHT), circ(w - 6, y, 2, FRAME_LIGHT)]
    return items


def walls(upper, lower=None, band_h=90, trim=None, cells=1):
    """Back wall, optional lower band `band_h` px tall above the floor."""
    w = CELL_W * cells
    items = [rect(WALL, CEIL, w - 2 * WALL, FLOOR_Y - CEIL, upper)]
    if lower:
        items.append(rect(WALL, FLOOR_Y - band_h, w - 2 * WALL, band_h, lower))
        if trim:
            items.append(rect(WALL, FLOOR_Y - band_h - 3, w - 2 * WALL, 4, trim))
    return items


def sack(x, y, w, h, fill="#dbc19d", label="#c4712f"):
    return "\n".join([
        path(f"M {x} {y + h} L {x} {y + h * 0.3} C {x} {y}, {x + w} {y}, {x + w} {y + h * 0.3} L {x + w} {y + h} Z", fill),
        rect(x + w * 0.2, y + h * 0.45, w * 0.6, h * 0.3, label),
        paw(x + w * 0.5, y + h * 0.62, h * 0.09, "#e7dbc5"),
        path(f"M {x + w * 0.3} {y + h * 0.12} L {x + w * 0.7} {y + h * 0.12}", stroke="#755d3d", w=3),
    ])


def tin(x, y, w, h, fill):
    return "\n".join([rect(x, y, w, h, fill), rect(x, y, w, 3, "#ffffff", 0.35), rect(x, y + h * 0.4, w, h * 0.3, "#e7dbc5", 0.7)])


def shelf(x, y, w, fill="#c9a16a"):
    return "\n".join([rect(x, y, w, 7, fill), rect(x, y + 7, w, 2, "#755d3d", 0.6)])


def cushion(cx, cy, rx, ry, fill):
    return "\n".join([ell(cx, cy, rx, ry, fill), ell(cx - rx * 0.2, cy - ry * 0.3, rx * 0.5, ry * 0.35, "#ffffff", 0.18)])


def picture(x, y, w, h, frame_c="#755d3d"):
    return [rect(x, y, w, h, frame_c), rect(x + 6, y + 6, w - 12, h - 12, "#78bcdd")]


def svg(name, cells, wall_items, abs_back, body, abs_front, note, ceiling_gap=None, raw=False):
    w = CELL_W * cells
    parts = [] if raw else list(wall_items) + list(abs_back)
    if body:
        parts.append(f'<g transform="translate({BODY_DX},{BODY_DY})">\n' + "\n".join(body) + "\n</g>")
    parts += list(abs_front)
    if not raw:
        parts += frame(cells, ceiling_gap)
    return (f'<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<!-- Cat Forge room tile "{name}", generated by tools/make_rooms.py. 4 px = 1 cat unit; '
            f'{cells} cell(s) of {CELL_W}x{CELL_H}; cats stand on y = {FLOOR_Y}. {note} -->\n'
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{CELL_H}" viewBox="0 0 {w} {CELL_H}">\n'
            + "\n".join(parts) + "\n</svg>\n")


# ----------------------------------------------------------------- rooms ----
def room_rock():
    rnd = random.Random(7)
    b = [rect(0, 0, CELL_W, CELL_H, "#3d281c")]
    for _ in range(18):
        b.append(ell(rnd.randint(10, CELL_W - 10), rnd.randint(10, CELL_H - 10), rnd.randint(18, 44), rnd.randint(8, 18), "#6a452f", 0.5))
    for _ in range(16):
        b.append(ell(rnd.randint(10, CELL_W - 10), rnd.randint(10, CELL_H - 10), rnd.randint(6, 15), rnd.randint(4, 10),
                     rnd.choice(["#677483", "#3c434c", "#64686b"])))
    b += [path("M 30 0 C 70 70, 50 150, 100 220 C 110 260, 90 300, 120 320", stroke="#755d3d", w=3, op=0.6),
          path("M 440 0 C 400 60, 460 110, 420 190 C 400 240, 460 280, 440 320", stroke="#755d3d", w=2.5, op=0.5)]
    return svg("rock", 1, [], [], [], b, "Unexcavated earth — the tile players dig into to expand.", raw=True)


def room_entrance():
    wl = walls("#e7dbc5", "#c9a16a", 90, "#755d3d")
    back = [glow(256)]
    b = [rect(40, 40, 96, 200, "#dbc19d"), rect(48, 48, 80, 192, "#3399cc"), rect(56, 58, 64, 64, "#78bcdd"),
         rect(86, 58, 4, 64, "#dbc19d"), rect(112, 150, 5, 18, "#f0b64a"),
         path("M 74 240 L 74 222 C 74 212, 102 212, 102 222 L 102 240 Z", "#1e5976"),
         rect(30, 234, 116, 6, "#d92644"), rect(34, 236, 108, 2, "#7e1627", 0.5)]
    b += [rect(160, 60, 100, 8, "#755d3d")]
    for hx in (172, 204, 236):
        b.append(path(f"M {hx} 68 L {hx} 82 L {hx + 6} 86", stroke="#64686b", w=3))
    b += [path("M 204 82 L 204 108", stroke="#64686b", w=2), rect(192, 108, 24, 34, "#f0b64a"), rect(196, 114, 16, 22, "#fbe6a0"),
          rect(190, 104, 28, 5, "#64686b"), rect(190, 142, 28, 4, "#64686b"),
          path("M 236 86 C 254 110, 240 140, 258 160", stroke="#d92644", w=3)]
    b += [rect(300, 30, 130, 66, "#755d3d"), rect(306, 36, 118, 54, "#e7dbc5"), paw(365, 68, 12, "#6a452f")]
    b += [rect(280, 178, 160, 12, "#c9a16a"), rect(280, 190, 160, 3, "#755d3d", 0.6),
          rect(288, 190, 10, 50, "#755d3d"), rect(422, 190, 10, 50, "#755d3d"), rect(296, 208, 128, 5, "#755d3d")]
    b += [prop("bowl", 170, s=0.9), prop("mouse", 400, s=0.9)]
    return svg("entrance", 1, wl, back, b, [light(256)], "Surface entrance: door to the outside, hooks, lantern, welcome mat, bench.")


def room_stairs():
    wl = walls("#9ba3ad", "#677483", 100)
    back = [glow(256, color="#c8cdd1", op=0.1)]
    steps, sw, sh = 12, 40, 24
    x0, top = WALL, FLOOR_Y - steps * sh
    pts = [f"M {x0} {FLOOR_Y}"]
    for i in range(steps):
        x = x0 + i * sw
        pts += [f"L {x} {FLOOR_Y - (i + 1) * sh}", f"L {x + sw} {FLOOR_Y - (i + 1) * sh}"]
    pts.append(f"L {CELL_W - WALL} {FLOOR_Y} Z")
    a = [path(" ".join(pts), "#755d3d")]
    for i in range(steps):
        x = x0 + i * sw
        y = FLOOR_Y - (i + 1) * sh
        a += [rect(x, y, sw, 6, "#dbc19d"), rect(x, y + 6, sw, 2, "#c9a16a")]
    a.append(rect(x0 + steps * sw, top, CELL_W - WALL - x0 - steps * sw, 6, "#dbc19d"))
    a.append(path(f"M {x0 + 20} {FLOOR_Y - 34} L {x0 + steps * sw} {top - 34}", stroke="#64686b", w=5))
    for i in range(0, steps, 2):
        x = x0 + i * sw + 20
        y = FLOOR_Y - (i + 1) * sh
        a.append(path(f"M {x} {y} L {x} {y - 34}", stroke="#64686b", w=4))
    gap = (x0 + steps * sw - 20, CELL_W - WALL)
    a.append(rect(gap[0], CEIL, gap[1] - gap[0], 5, "#1e1e24"))
    return svg("stairs", 1, wl, back, [], a + [light(140, 60)],
               "Stairwell: climbs bottom-left to top-right, ceiling open on the right for the tile above.", ceiling_gap=gap)


def room_dorm():
    wl = walls("#c8dde9", "#78bcdd", 96, "#3399cc")
    back = [glow(256, color="#f0b64a", op=0.08)]
    b = [rect(30, 20, 8, 220, "#755d3d"), rect(160, 20, 8, 220, "#755d3d"), rect(30, 16, 138, 6, "#755d3d")]
    for y, blanket in ((92, "#d92644"), (166, "#3399cc"), (240, "#4f9a5a")):
        b += [rect(30, y - 8, 138, 8, "#c9a16a"), rect(36, y - 24, 126, 16, "#e7dbc5"), rect(40, y - 27, 30, 13, "#efe7d9"),
              rect(76, y - 22, 86, 14, blanket), rect(76, y - 22, 86, 3, "#ffffff", 0.25)]
    for y in range(110, 236, 20):
        b.append(rect(174, y, 18, 4, "#dbc19d"))
    b += [rect(172, 92, 3, 148, "#c9a16a"), rect(191, 92, 3, 148, "#c9a16a")]
    b += picture(270, 30, 80, 60) + [ell(310, 62, 18, 8, "#3399cc"), path("M 292 62 L 284 56 L 286 62 L 284 68 Z", "#3399cc"), circ(321, 60, 2, "#e7dbc5")]
    b += [ell(350, 236, 84, 9, "#7e1627"), ell(350, 236, 74, 6, "#d92644")]
    b += [prop("crate", 212, s=0.8), rect(234, 160, 12, 18, "#64686b"), circ(240, 152, 12, "#f0b64a", 0.25), circ(240, 152, 7, "#f0b64a")]
    b += [prop("bed", 300, s=1.0), prop("yarn", 400, s=0.7)]
    return svg("dorm", 1, wl, back, b, [light(330, 70)], "Dormitory: three-tier bunk, a bed, a rug and a night light.")


def room_kitchen():
    wl = walls("#e7dbc5")
    for row, y in enumerate((FLOOR_Y - 120, FLOOR_Y - 96)):
        for i, x in enumerate(range(WALL, CELL_W - WALL, 24)):
            wl.append(rect(x, y, 23, 23, "#c8dde9" if (i + row) % 2 == 0 else "#78bcdd"))
    wl.append(rect(WALL, FLOOR_Y - 72, CELL_W - 2 * WALL, 72, "#dbc19d"))
    back = [glow(256, op=0.1)]
    b = [shelf(40, 40, 220), shelf(40, 80, 220)]
    for i, c in enumerate(("#d92644", "#f0b64a", "#3399cc", "#d92644", "#4f9a5a")):
        b.append(tin(48 + i * 40, 14, 26, 26, c))
    for i, c in enumerate(("#3399cc", "#e67084", "#f0b64a")):
        b.append(tin(52 + i * 44, 54, 30, 26, c))
    b += [prop("fish", 190, ground=80, s=0.8)]
    b += [rect(20, 150, 260, 10, "#9ba3ad"), rect(20, 160, 260, 80, "#c9a16a")]
    for x in (30, 114, 198):
        b += [rect(x, 168, 72, 64, "#dbc19d"), rect(x + 6, 174, 60, 52, "#c9a16a", 0.5), rect(x + 31, 196, 10, 4, "#64686b")]
    b += [rect(20, 150, 260, 3, "#c8cdd1")]
    b += [path("M 70 150 L 78 112 L 148 112 L 156 150 Z", "#64686b"), rect(66, 108, 94, 8, "#3c434c"), rect(80, 100, 66, 8, "#64686b"),
          ell(113, 100, 12, 4, "#3c434c"), ell(100, 84, 8, 5, "#c8cdd1", 0.35), ell(122, 74, 6, 4, "#c8cdd1", 0.25)]
    b += [rect(196, 122, 60, 28, "#d92644"), rect(202, 128, 48, 16, "#e7dbc5"), paw(226, 137, 4, "#6a452f")]
    b += [sack(248, 176, 46, 64), prop("bowl", 290, s=0.95), prop("bowl", 368, s=0.95)]
    return svg("kitchen", 1, wl, back, b, [light(256)], "Kitchen / feeding station: counter, big pot, tins, kibble sack and bowls.")


def room_workshop():
    cells = 2
    wl = walls("#c9a16a", cells=cells) + [rect(WALL, FLOOR_Y - 6, CELL_W * cells - 2 * WALL, 6, "#755d3d")]
    for y in range(CEIL + 24, FLOOR_Y - 6, 24):
        wl.append(path(f"M {WALL} {y} L {CELL_W * cells - WALL} {y}", stroke="#755d3d", w=2, op=0.35))
    back = [glow(256, op=0.1), glow(768, op=0.1)]
    b = [rect(60, 10, 270, 120, "#dbc19d")]
    for y in range(22, 126, 16):
        for x in range(72, 326, 16):
            b.append(circ(x, y, 1.6, "#755d3d", 0.45))
    b += [path("M 90 30 L 90 100", stroke="#755d3d", w=5), rect(80, 24, 22, 14, "#64686b"),
          path("M 130 32 L 200 32 L 200 42 L 136 46 Z", "#acb3b9"), rect(118, 28, 14, 16, "#755d3d"),
          path("M 236 30 L 256 100", stroke="#64686b", w=6), circ(236, 28, 8, "#64686b"), circ(236, 28, 3, "#dbc19d"),
          rect(286, 28, 20, 80, "#c9a16a"), rect(282, 24, 28, 8, "#64686b"),
          path("M 140 74 L 210 74", stroke="#755d3d", w=4), rect(206, 66, 20, 16, "#64686b"),
          circ(110, 106, 10, "#64686b"), circ(110, 106, 5, "#dbc19d")]
    b += [prop("workbench", 30), prop("sawhorse", 350, s=0.95), prop("planks", 500, s=0.95), prop("toolbox", 600, s=0.9),
          prop("anvil", 690, s=0.95), prop("bucket", 790), prop("barrel", 850, s=0.95)]
    b += [rect(620, 10, 300, 8, "#755d3d"), rect(620, 76, 300, 8, "#755d3d")]
    b += [prop("crate", 630, ground=76, s=0.6), prop("bucket", 712, ground=76, s=0.8), prop("bricks", 760, ground=76, s=0.6), prop("logs", 840, ground=76, s=0.5)]
    b += [prop("mouse", 760, ground=10, s=0.8), tin(640, -14, 22, 22, "#3399cc"), tin(670, -14, 22, 22, "#d92644"), prop("fish", 840, ground=10, s=0.7)]
    return svg("workshop", cells, wl, back, b, [light(256), light(768)], "Workshop (two cells): pegboard of tools, workbench, sawhorse, anvil, materials.")


def room_storage():
    wl = walls("#9ba3ad", "#677483", 100)
    back = [glow(256, color="#c8cdd1", op=0.1)]
    b = [rect(30, 10, 6, 230, "#64686b"), rect(210, 10, 6, 230, "#64686b"), rect(30, 10, 186, 4, "#64686b")]
    for y in (90, 166, 240):
        b.append(rect(30, y - 6, 186, 6, "#64686b"))
    b += [prop("crate", 40, ground=84, s=0.7), prop("barrel", 100, ground=84, s=0.65), prop("toolbox", 146, ground=84, s=0.7),
          prop("box", 40, ground=160, s=0.6), prop("bucket", 134, ground=160, s=0.8), prop("fish", 166, ground=160, s=0.7),
          prop("barrel", 40, s=0.9), prop("crate", 116, s=0.9)]
    b += [sack(240, 170, 50, 70), sack(292, 176, 46, 64), sack(264, 112, 48, 62)]
    b += [prop("bricks", 350, s=0.9), prop("planks", 340, ground=190, s=0.7), prop("logs", 360, ground=150, s=0.6)]
    b += [rect(370, 20, 64, 54, "#e7dbc5"), rect(374, 24, 56, 46, "#dbc19d"), paw(402, 50, 6, "#6a452f"),
          path("M 376 30 L 428 30", stroke="#3c434c", w=2), path("M 376 38 L 412 38", stroke="#3c434c", w=2),
          path("M 376 46 L 422 46", stroke="#3c434c", w=2)]
    return svg("storage", 1, wl, back, b, [light(256)], "Storage: shelving of crates, barrels and tins, sacks and stacked materials.")


def room_clinic():
    wl = walls("#efe7d9", "#78bcdd", 100, "#3399cc")
    back = [glow(256, color="#ffffff", op=0.12)]
    b = [rect(40, 150, 176, 12, "#c8cdd1"), rect(40, 162, 176, 4, "#9ba3ad"), rect(50, 166, 10, 74, "#64686b"), rect(196, 166, 10, 74, "#64686b"),
         rect(60, 140, 60, 10, "#3399cc"), rect(60, 140, 60, 3, "#78bcdd"), rect(150, 142, 44, 8, "#e7dbc5")]
    b += [rect(236, 50, 6, 180, "#64686b"), ell(239, 232, 22, 6, "#64686b"), rect(220, 30, 44, 10, "#64686b"),
          rect(224, 40, 22, 44, "#78bcdd"), rect(224, 40, 22, 4, "#3399cc"), path("M 235 84 C 235 110, 140 110, 140 140", stroke="#c8dde9", w=2)]
    b += [rect(280, 20, 140, 96, "#e7dbc5"), rect(280, 20, 140, 96, "none", extra=' stroke="#3c434c" stroke-width="5"'),
          rect(348, 20, 4, 96, "#3c434c"), rect(280, 66, 140, 4, "#3c434c"),
          rect(290, 40, 12, 22, "#78bcdd"), rect(306, 36, 12, 26, "#d92644"), rect(322, 42, 12, 20, "#f0b64a"),
          rect(360, 38, 22, 24, "#e7dbc5"), rect(360, 38, 22, 4, "#3399cc"), rect(388, 42, 14, 20, "#78bcdd"),
          rect(290, 82, 26, 22, "#e7dbc5"), rect(290, 82, 26, 3, "#d92644"), rect(322, 86, 18, 18, "#c8dde9"),
          rect(362, 80, 44, 24, "#e7dbc5"), rect(362, 80, 44, 24, "none", extra=' stroke="#3399cc" stroke-width="2"')]
    b += [rect(310, 118, 12, 4, "#3c434c"), rect(332, 118, 12, 4, "#3c434c")]
    b += [rect(336, 0, 28, 28, "#3399cc"), rect(345, 4, 10, 20, "#e7dbc5"), rect(340, 9, 20, 10, "#e7dbc5")]
    b += [rect(290, 190, 104, 8, "#c8cdd1"), rect(294, 198, 6, 42, "#64686b"), rect(384, 198, 6, 42, "#64686b"), rect(290, 220, 104, 6, "#c8cdd1"),
          circ(300, 238, 4, "#3c434c"), circ(388, 238, 4, "#3c434c"),
          rect(302, 176, 30, 14, "#e7dbc5"), rect(302, 176, 30, 4, "#d92644"), circ(358, 182, 8, "#78bcdd"), rect(344, 226, 40, 6, "#3399cc")]
    b += [rect(404, 200, 44, 40, "#64686b"), rect(410, 206, 32, 22, "#e7dbc5"), path("M 426 224 L 434 212", stroke="#d92644", w=2), rect(414, 232, 24, 4, "#3c434c")]
    return svg("clinic", 1, wl, back, b, [light(256)], "Clinic: exam table, medicine cabinet, drip stand, trolley and scales.")


def room_nursery():
    wl = walls("#f0c1c7", "#e9a3ad", 96, "#d92644")
    back = [glow(340, color="#f0b64a", op=0.18)]
    for i, x in enumerate(range(24, CELL_W - 30, 40)):
        c = ("#d92644", "#f0b64a", "#3399cc", "#4f9a5a")[i % 4]
        back.append(path(f"M {x} 34 L {x + 32} 34 L {x + 16} 58 Z", c))
    back.append(path(f"M {WALL} 34 C 140 28, 380 28, {CELL_W - WALL} 34", stroke="#755d3d", w=2))
    lamp_y = 130
    front = [cord(340, lamp_y), path(f"M 310 {lamp_y + 30} C 310 {lamp_y + 6}, 370 {lamp_y + 6}, 370 {lamp_y + 30} Z", "#f0b64a"),
             rect(308, lamp_y + 28, 64, 5, "#c4712f"), ell(340, lamp_y + 34, 10, 4, "#fbe6a0")]
    b = [rect(40, 200, 8, 40, "#dbc19d"), rect(136, 200, 8, 40, "#dbc19d"), rect(232, 200, 8, 40, "#dbc19d"),
         rect(40, 206, 200, 5, "#dbc19d"), rect(40, 222, 200, 5, "#dbc19d")]
    b += [prop("bed", 50, ground=232, s=0.6), prop("bed", 146, ground=232, s=0.6), prop("mouse", 178, ground=222, s=0.7)]
    b += [prop("yarn", 252, s=0.8), cushion(390, 226, 46, 14, "#78bcdd"), cushion(420, 210, 34, 12, "#e67084"), cushion(376, 200, 30, 11, "#f0b64a")]
    b += [rect(40, 96, 100, 60, "#e7dbc5"), rect(40, 96, 100, 60, "none", extra=' stroke="#755d3d" stroke-width="4"'), paw(90, 128, 10, "#e9a3ad")]
    b += [shelf(160, 150, 100, "#dbc19d"), prop("fish", 172, ground=150, s=0.6), prop("yarn", 216, ground=150, s=0.45)]
    return svg("nursery", 1, wl, back, b, front + [light(150, 60)], "Nursery: kitten pen with little beds, toys, bunting and a warm lamp.")


def room_garden():
    wl = walls("#9ba3ad", "#677483", 100)
    back = [glow(150, color="#78bcdd", op=0.2), glow(370, color="#78bcdd", op=0.2)]
    front = []
    for x in (150, 370):
        front += [rect(x - 64, CEIL, 128, 6, "#c8dde9"), rect(x - 60, CEIL + 6, 120, 3, "#78bcdd", 0.8)]
    front.append(path(f"M 24 {CEIL} L 24 {FLOOR_Y - 250} L 466 {FLOOR_Y - 250} L 466 {FLOOR_Y - 154}", stroke="#64686b", w=5))
    front.append(circ(466, FLOOR_Y - 200, 6, "#d92644"))
    b = []
    for y_top, x0, x1 in ((72, 60, 400), (160, 30, 430)):
        b += [rect(x0, y_top, x1 - x0, 30, "#755d3d"), rect(x0 + 4, y_top + 3, x1 - x0 - 8, 8, "#3d281c"),
              rect(x0 - 6, y_top + 30, 8, 10, "#64686b"), rect(x1 - 2, y_top + 30, 8, 10, "#64686b")]
        for i, x in enumerate(range(x0 + 16, x1 - 10, 30)):
            g1, g2 = ("#4f9a5a", "#6fb379") if i % 2 == 0 else ("#3d7a46", "#4f9a5a")
            b += [path(f"M {x} {y_top + 6} C {x - 14} {y_top - 6}, {x - 10} {y_top - 24}, {x - 2} {y_top - 30} C {x + 2} {y_top - 14}, {x + 4} {y_top - 4}, {x} {y_top + 6} Z", g1),
                  path(f"M {x} {y_top + 6} C {x + 14} {y_top - 4}, {x + 12} {y_top - 20}, {x + 6} {y_top - 26} C {x + 2} {y_top - 12}, {x} {y_top - 2}, {x} {y_top + 6} Z", g2)]
    b += [prop("bucket", 408), path("M 384 190 C 384 176, 424 176, 424 190 L 424 212 L 384 212 Z", "#64686b"),
          path("M 384 196 L 362 180", stroke="#64686b", w=6), ell(360, 178, 5, 3, "#64686b"), path("M 358 184 L 350 200", stroke="#78bcdd", w=2)]
    b += [prop("plant", 4, s=0.7)]
    return svg("garden", 1, wl, back, b, front, "Garden: grow lights over two planter tiers of greens and catnip, watering can, bucket.")


def room_power():
    wl = walls("#677483", "#3c434c", 100)
    for i, x in enumerate(range(WALL, CELL_W - WALL, 24)):
        y = FLOOR_Y - 100
        wl.append(path(f"M {x} {y} L {x + 12} {y} L {x + 24} {y - 12} L {x + 12} {y - 12} Z", "#f0b64a" if i % 2 == 0 else "#3c434c"))
    back = [glow(256, color="#d92644", op=0.08)]
    front = [path(f"M 269 {FLOOR_Y - 130} L 269 {CEIL}", stroke="#3c434c", w=14), path(f"M 269 {FLOOR_Y - 190} L 269 {CEIL}", stroke="#64686b", w=6)]
    b = [rect(60, 120, 200, 120, "#64686b"), rect(60, 120, 200, 6, "#acb3b9", 0.6), rect(70, 132, 80, 60, "#3c434c"), rect(160, 132, 90, 60, "#3c434c"),
         rect(76, 200, 174, 30, "#3c434c"), circ(110, 162, 26, "#3c434c"), circ(110, 162, 22, "#64686b")]
    for a in (0, 45, 90, 135):
        b.append(f'<path d="M 88 162 L 132 162" stroke="#acb3b9" stroke-width="3" transform="rotate({a} 110 162)"/>')
    b += [circ(110, 162, 5, "#acb3b9"), circ(195, 150, 14, "#e7dbc5"), path("M 195 150 L 203 142", stroke="#d92644", w=2), circ(195, 150, 2, "#3c434c"),
          circ(232, 150, 14, "#e7dbc5"), path("M 232 150 L 236 140", stroke="#3c434c", w=2), circ(232, 150, 2, "#3c434c"),
          rect(180, 172, 60, 12, "#3c434c"), circ(190, 178, 3, "#4f9a5a"), circ(202, 178, 3, "#4f9a5a"), circ(214, 178, 3, "#d92644"),
          rect(230, 110, 14, 10, "#3c434c")]
    b += [rect(120, 96, 12, 24, "#3c434c"), circ(126, 96, 8, "#d92644"), circ(126, 96, 16, "#d92644", 0.2)]
    b += [rect(320, 30, 96, 116, "#9ba3ad"), rect(326, 36, 84, 104, "#677483"), rect(332, 42, 72, 30, "#3c434c"),
          circ(344, 56, 4, "#4f9a5a"), circ(358, 56, 4, "#4f9a5a"), circ(372, 56, 4, "#f0b64a"), circ(386, 56, 4, "#d92644")]
    for i in range(4):
        b += [rect(334 + i * 18, 82, 10, 44, "#3c434c"), rect(336 + i * 18, 86 if i != 2 else 106, 6, 14, "#acb3b9")]
    b += [path("M 260 140 C 290 140, 290 160, 320 160", stroke="#3c434c", w=5), path("M 260 150 C 300 150, 300 200, 350 200 L 350 146", stroke="#3c434c", w=5)]
    b += [prop("barrel", 376, s=0.85), rect(312, 208, 30, 32, "#d92644"), rect(312, 208, 30, 4, "#e67084"), rect(322, 202, 12, 8, "#7e1627")]
    return svg("power", 1, wl, back, b, front + [light(256, 60, "#e7dbc5")], "Power: salvaged generator with a flywheel, gauges, fuse box, fuel barrel and jerry can.")


def room_water():
    wl = walls("#9ba3ad", "#677483", 100)
    back = [glow(256, color="#78bcdd", op=0.1)]
    b = [rect(40, 0, 190, 240, "#3399cc"), rect(40, 0, 24, 240, "#1e5976"), rect(206, 0, 24, 240, "#1e5976", 0.6), rect(72, 0, 14, 240, "#78bcdd", 0.4),
         ell(135, 0, 95, 14, "#78bcdd"), ell(135, 0, 74, 9, "#3399cc")]
    for y in (40, 130, 210):
        b += [rect(36, y, 198, 10, "#64686b"), rect(36, y, 198, 3, "#acb3b9", 0.5)]
    b += [rect(156, 60, 30, 130, "#c8dde9"), rect(156, 110, 30, 80, "#3399cc"), rect(156, 110, 30, 3, "#78bcdd"), rect(156, 60, 30, 130, "none", extra=' stroke="#64686b" stroke-width="3"')]
    front = [path(f"M 167 {FLOOR_Y - 240} L 167 {CEIL + 20} L 330 {CEIL + 20} L 330 {FLOOR_Y - 110}", stroke="#64686b", w=8),
             path(f"M 167 {FLOOR_Y - 240} L 167 {CEIL + 20} L 330 {CEIL + 20} L 330 {FLOOR_Y - 110}", stroke="#acb3b9", w=2, op=0.5)]
    b += [rect(268, 130, 60, 50, "#64686b"), rect(268, 130, 60, 5, "#acb3b9", 0.6), rect(278, 180, 40, 60, "#3c434c"),
          circ(298, 156, 18, "#d92644"), circ(298, 156, 13, "#64686b"), path("M 298 138 L 298 174 M 280 156 L 316 156", stroke="#d92644", w=4), circ(298, 156, 4, "#7e1627")]
    b += [path("M 328 150 L 390 150 L 390 170", stroke="#64686b", w=7), path("M 382 170 L 398 170", stroke="#64686b", w=5),
          path("M 390 178 C 386 186, 386 190, 390 192 C 394 190, 394 186, 390 178 Z", "#78bcdd"), prop("bucket", 370, s=1.0),
          ell(370, 238, 40, 5, "#78bcdd", 0.35)]
    b += [rect(250, 40, 100, 8, "#755d3d"), prop("bucket", 262, ground=40, s=0.7), tin(306, 16, 20, 24, "#3399cc")]
    return svg("water", 1, wl, back, b, front + [light(256, 60)], "Water: storage tank with level gauge, pump with a red valve wheel, tap and buckets.")


def room_lounge():
    wl = walls("#bb9e81", "#6c5c4b", 100)
    back = [glow(256, op=0.1)]
    b = []
    for x, y, w in ((210, 176, 70), (270, 132, 70), (330, 88, 70), (392, 44, 50)):
        b += [rect(x, y, w, 10, "#c9a16a"), rect(x, y + 10, w, 3, "#755d3d", 0.6), path(f"M {x + 8} {y + 13} L {x + 8} {y + 30} L {x + 24} {y + 13}", "#755d3d")]
    b += [prop("post", 30), prop("yarn", 134, s=0.9), prop("bed", 250, s=0.9), cushion(400, 224, 46, 14, "#d92644"), cushion(422, 206, 34, 12, "#3399cc")]
    b += [path("M 310 200 C 310 176, 390 176, 390 200 L 390 240 L 310 240 Z", "#f0b64a"), ell(350, 200, 40, 12, "#c4712f"), ell(350, 200, 30, 8, "#3d281c")]
    b += picture(40, 30, 130, 76) + [ell(130, 90, 32, 8, "#4f9a5a"), circ(80, 58, 12, "#f0b64a"), prop("fish", 70, ground=96, s=0.5)]
    b += [prop("mouse", 196, s=0.9)]
    return svg("lounge", 1, wl, back, b, [light(256)], "Lounge: scratching post, climbing shelves, a tunnel, cushions, a bed and toys.")


def room_construction():
    wl = walls("#677483")
    back = [glow(160, color="#f0b64a", op=0.12)]
    b = [path("M 260 40 L 420 40 L 420 200 L 260 200 Z", stroke="#78bcdd", w=3, op=0.7, dash="10 6"),
         path("M 260 120 L 420 120", stroke="#78bcdd", w=3, op=0.7, dash="10 6"),
         path("M 60 150 L 210 150 L 210 236", stroke="#78bcdd", w=3, op=0.7, dash="10 6")]
    b += [rect(40, 0, 6, 240, "#64686b"), rect(170, 0, 6, 240, "#64686b"), rect(40, 0, 136, 5, "#64686b"), rect(40, 110, 136, 5, "#64686b"),
          rect(34, 115, 148, 8, "#c9a16a"), rect(34, 123, 148, 2, "#755d3d", 0.6),
          path("M 46 5 L 170 110", stroke="#64686b", w=3), path("M 170 5 L 46 110", stroke="#64686b", w=3)]
    b += [prop("bucket", 60, ground=115, s=0.8), prop("toolbox", 104, ground=115, s=0.7)]
    front = [cord(160, 100), circ(160, 110, 9, "#f0b64a"), circ(160, 110, 18, "#f0b64a", 0.2), rect(154, 98, 12, 6, "#3c434c")]
    b += [prop("planks", 210), prop("bricks", 350, s=0.9), prop("sawhorse", 262, s=0.8), prop("wheelbarrow", 350, ground=190, s=0.6)]
    return svg("construction", 1, wl, back, b, front + [light(340, 60, "#9ba3ad")], "Under construction: bare shell with blueprint lines, scaffold, work light and materials.")


ROOMS = {
    "rock": room_rock, "entrance": room_entrance, "stairs": room_stairs, "dorm": room_dorm,
    "kitchen": room_kitchen, "workshop": room_workshop, "storage": room_storage, "clinic": room_clinic,
    "nursery": room_nursery, "garden": room_garden, "power": room_power, "water": room_water,
    "lounge": room_lounge, "construction": room_construction,
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, fn in ROOMS.items():
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8", newline="\n") as f:
            f.write(fn())
        print("wrote", name)
