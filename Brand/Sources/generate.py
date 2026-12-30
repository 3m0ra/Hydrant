#!/usr/bin/env python3
"""Draws the adopted icon (A), the other two proposals and the logos as SVG, from original geometry. No external assets.

Usage: python3 Brand/Sources/generate.py   (then scripts/export-icons.sh for the PNG files)"""
import pathlib

OUT = pathlib.Path(__file__).resolve().parent.parent
RED, DEEP, HIGH, IVORY, GRAPHITE, STEEL = "#E53935", "#B71C1C", "#FF6259", "#F5F3EE", "#252525", "#8E9297"
PLATE = f'<rect x="100" y="100" width="824" height="824" rx="185" fill="{IVORY}"/>'

def rect(x, y, w, h, r, fill, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {extra}/>'

def mirrored(shapes):
    return shapes + f'<g transform="matrix(-1 0 0 1 1024 0)">{shapes}</g>'

def poly(cx, cy, r, n, fill, turn=-90):
    from math import cos, radians, sin
    pts = " ".join(f"{cx + r * cos(radians(turn + 360 * i / n)):.1f},{cy + r * sin(radians(turn + 360 * i / n)):.1f}" for i in range(n))
    return f'<polygon points="{pts}" fill="{fill}" stroke="{fill}" stroke-width="6" stroke-linejoin="round"/>'

def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'<defs>{defs}</defs>{body}</svg>\n')

DOME = "M368 380C368 292 428 246 512 246S656 292 656 380Z"

def variant_a(plate=PLATE):
    """Flat: four tones, no gradients. The right half is in shade. This is the adopted icon."""
    s = rect(472, 188, 80, 52, 12, DEEP) + rect(444, 226, 136, 30, 12, RED)
    s += f'<path d="{DOME}" fill="{RED}"/>' + rect(384, 400, 256, 340, 0, RED)
    s += f'<path d="M548 248C612 258 656 304 656 380H548Z" fill="{DEEP}" opacity=".55"/>' + rect(548, 400, 92, 340, 0, DEEP, 'opacity=".55"')
    s += mirrored(rect(330, 484, 66, 104, 0, DEEP) + rect(282, 464, 60, 144, 16, RED) + rect(256, 508, 34, 56, 10, DEEP))
    s += rect(338, 372, 348, 48, 16, RED) + rect(338, 404, 348, 16, 8, DEEP)
    s += "".join(f'<circle cx="{x}" cy="{y}" r="9" fill="{STEEL}"/>' for x, y in [(372, 388), (442, 388), (512, 388), (582, 388), (652, 388)])
    s += f'<circle cx="512" cy="556" r="92" fill="{DEEP}"/><circle cx="512" cy="550" r="78" fill="{HIGH}"/>' + poly(512, 550, 30, 5, DEEP)
    s += rect(326, 728, 372, 46, 14, RED) + rect(326, 760, 372, 14, 7, DEEP) + f'<circle cx="362" cy="745" r="9" fill="{STEEL}"/><circle cx="662" cy="745" r="9" fill="{STEEL}"/>' + rect(292, 774, 440, 62, 18, RED) + rect(292, 818, 440, 18, 9, DEEP)
    return svg(plate + s)

def gradient(name, stops, horizontal=True):
    axis = 'x1="0" y1="0" x2="1" y2="0"' if horizontal else 'x1="0" y1="0" x2="0" y2="1"'
    return f'<linearGradient id="{name}" {axis}>' + "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops) + "</linearGradient>"

def radial(name, stops, cx=.36, cy=.3):
    return f'<radialGradient id="{name}" cx="{cx}" cy="{cy}" r=".85">' + "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops) + "</radialGradient>"

BODY = [(0, "#A81A18"), (.14, "#D5302C"), (.32, HIGH), (.46, RED), (.78, "#C32522"), (1, "#8E1414")]
SHADOW = '<filter id="soft" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>'
METAL = [(0, "#E9EBED"), (.45, STEEL), (1, "#5E6368")]

def ground(w=250):
    return f'<ellipse cx="512" cy="838" rx="{w}" ry="20" fill="{GRAPHITE}" opacity=".28" filter="url(#soft)"/>'

def bolts(xs, y, r=10):
    return "".join(f'<circle cx="{x}" cy="{y + 2}" r="{r}" fill="#7A1010"/><circle cx="{x}" cy="{y}" r="{r}" fill="url(#metal)"/>' for x in xs)

def variant_b():
    """Three-dimensional: one light from the upper left, soft contact shadows."""
    defs = (gradient("body", BODY) + gradient("under", [(0, "#5E0A0A"), (1, "#B71C1C00")], False) + radial("dome", [(0, "#FF7A70"), (.4, RED), (1, "#8E1414")])
            + radial("cap", [(0, "#FF7A70"), (.5, RED), (1, "#A01816")]) + radial("metal", METAL) + SHADOW)
    u = "url(#body)"
    fade = lambda x, y, w, h: rect(x, y, w, h, 0, "url(#under)", 'opacity=".5"')
    s = ground() + rect(470, 184, 84, 62, 14, u) + rect(440, 228, 144, 32, 14, u)
    s += f'<path d="{DOME}" fill="url(#dome)"/><path d="M412 350C416 306 446 280 484 272" fill="none" stroke="#fff" stroke-width="13" stroke-linecap="round" opacity=".4"/>'
    s += rect(384, 400, 256, 340, 0, u)
    s += mirrored(rect(332, 486, 64, 100, 0, "url(#side)") + rect(280, 464, 62, 144, 20, "url(#side)") + rect(252, 506, 36, 60, 12, "url(#side)"))
    defs += gradient("side", [(0, HIGH), (.35, RED), (1, "#8E1414")], False)
    s += fade(384, 420, 256, 34) + rect(336, 372, 352, 50, 18, u) + bolts([372, 442, 512, 582, 652], 397)
    s += f'<ellipse cx="520" cy="566" rx="98" ry="98" fill="#5E0A0A" opacity=".45" filter="url(#soft)"/>'
    s += '<circle cx="512" cy="552" r="94" fill="#A01816"/><circle cx="512" cy="546" r="86" fill="url(#cap)"/><circle cx="512" cy="546" r="60" fill="none" stroke="#8E1414" stroke-width="5" opacity=".5"/>'
    s += poly(512, 550, 31, 5, "#8E1414") + poly(512, 545, 29, 5, "#F04A44")
    s += rect(324, 726, 376, 50, 16, u) + bolts([362, 662], 751) + rect(288, 774, 448, 64, 20, u) + fade(300, 776, 424, 12)
    return svg(PLATE + s, defs)

def variant_c():
    """Vintage American: fluted barrel, stepped bonnet, steel caps and chain, simplified."""
    defs = gradient("body", BODY) + radial("metal", METAL) + gradient("steel", [(0, "#F1F2F3"), (.4, "#B4B8BC"), (1, "#686D72")], False) + SHADOW
    defs += gradient("side", [(0, HIGH), (.35, RED), (1, "#8E1414")], False)
    u = "url(#body)"
    s = ground(240) + poly(512, 204, 34, 5, "#7F868C") + poly(512, 200, 33, 5, "#C3C7CA") + rect(462, 226, 100, 26, 12, u)
    s += f'<path d="M420 330C424 278 460 248 512 248S600 278 604 330Z" fill="{u}"/>'
    s += rect(396, 322, 232, 28, 13, u) + f'<path d="M382 392C384 362 402 346 428 346H596C622 346 640 362 642 392Z" fill="{u}"/>'
    s += "".join(f'<path d="M{512 + d * .55:.0f} 262Q{512 + d} 286 {512 + d * 1.18:.0f} 322" fill="none" stroke="#8E1414" stroke-width="7" stroke-linecap="round" opacity=".55"/>' for d in (-62, -22, 22, 62))
    s += f'<path d="M396 420H628L640 736H384Z" fill="{u}"/>'
    s += "".join(f'<path d="M{x} 446L{x + (x - 512) * .05:.0f} 712" stroke="#8E1414" stroke-width="8" stroke-linecap="round" opacity=".45"/>' for x in (424, 458, 566, 600))
    s += rect(344, 386, 336, 44, 16, u) + bolts([378, 445, 512, 579, 646], 408, 11)
    s += mirrored(rect(340, 494, 62, 92, 0, "url(#side)") + rect(318, 476, 30, 128, 12, "url(#side)") + rect(278, 486, 46, 108, 16, "url(#steel)") + rect(254, 518, 30, 44, 9, "url(#steel)"))
    s += f'<path d="M302 594C312 660 372 676 420 640" fill="none" stroke="{GRAPHITE}" stroke-width="9" stroke-linecap="round" stroke-dasharray="1 15"/>'
    s += '<circle cx="512" cy="556" r="96" fill="#8E1414"/><circle cx="512" cy="550" r="90" fill="url(#side)"/>' + '<circle cx="512" cy="550" r="66" fill="#6B0E0E" opacity=".5"/><circle cx="512" cy="546" r="62" fill="url(#metal)"/>' + poly(512, 548, 25, 5, "#5E6368") + poly(512, 544, 24, 5, "#D9DCDE")
    s += rect(352, 700, 320, 34, 14, u) + rect(326, 730, 372, 46, 16, u) + bolts([362, 662], 753, 11)
    s += f'<path d="M318 776H706L738 822Q742 838 724 838H300Q282 838 286 822Z" fill="{u}"/>'
    return svg(PLATE + s, defs)

def symbol():
    """One-colour mark for menus and documents."""
    s = rect(470, 150, 84, 60, 14, GRAPHITE) + f'<path d="M344 372C344 268 416 214 512 214S680 268 680 372Z" fill="{GRAPHITE}"/>' + rect(308, 388, 408, 56, 20, GRAPHITE)
    s += '<path fill="%s" fill-rule="evenodd" d="M364 460H660V770H364ZM512 520a88 88 0 1 0 0 176a88 88 0 1 0 0-176Z"/><circle cx="512" cy="608" r="52" fill="%s"/>' % (GRAPHITE, GRAPHITE)
    s += mirrored(rect(296, 540, 52, 136, 0, GRAPHITE) + rect(226, 516, 54, 184, 20, GRAPHITE)) + rect(268, 786, 488, 88, 26, GRAPHITE)
    return svg(s)

(OUT / "Logo").mkdir(exist_ok=True)
for name, body in {"Sources/icon-a-flat": variant_a(), "Sources/icon-b-dimensional": variant_b(),
                   "Sources/icon-c-vintage": variant_c(), "Logo/hydrant-symbol-mono": symbol(),
                   "Logo/hydrant-logo": variant_a(plate="")}.items():
    (OUT / f"{name}.svg").write_text(body)
