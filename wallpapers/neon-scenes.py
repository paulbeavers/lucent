#!/usr/bin/env python3
"""neon-scenes.py <design> <width> <height> <out.svg>

Cartoon wallpapers for the Neon Blue theme, drawn as SVG: `orbit` (space) and
`reef` (undersea). `orbit` is shipped, and is install.sh's DEFAULT_WALLPAPER;
`reef` is kept as an alternative, a command away. To re-render what ships:

    for s in 3840x2160 5120x2880 5120x2160; do
        ./neon-scenes.py orbit ${s%x*} ${s#*x} /tmp/orbit.svg
        rsvg-convert /tmp/orbit.svg | magick - -strip starch-orbit-$s.png
    done

The starch mark is part of each scene, not laid over it: on `orbit` it is a
neon mountain on a moon's horizon, on `reef` a glowing rock on the sea floor.
Both stand off to one side, low, where windows rarely cover them; a mark in the
middle is what the lattice design rejected (see make-wallpaper.sh).

The colours are Neon Blue's roles (config/hypr/themes/neon-blue.theme): its
blues for anything lit, its orange, pink, yellow and green for accents.

The scene is drawn 2160 units high and as wide as the canvas's aspect makes
it, so every render is sharp at its own size: 3840x2160 and 5120x2880 are the
same picture, and 5120x2160 is a wider one. Backgrounds stretch to the width;
everything round (planets, fish, the mark) keeps its shape and moves along
with the width instead, anchored by where it sits in the 3840 layout. The
random scatter (stars, bubbles) is seeded, so a render is reproducible.
"""
import math
import random
import sys

# Neon Blue's roles.
BASE = "#070c12"
TEXT = "#80e8ff"
MAUVE = "#66f5ff"   # the bright blue
BLUE = "#5c9fff"
DEEP = "#1a66ff"
ORANGE = "#ff9a1f"
PEACH = "#ff8c00"
PINK = "#ff44cc"
YELLOW = "#ffe814"
GREEN = "#39ff14"
TEAL = "#00ffd5"
SAPPHIRE = "#00d4ff"
INK = "#06102e"     # cartoon outline


class Scene:
    """Collects layers. bg() stretches to the frame's width; at() keeps a
    shape's proportions and moves it as the frame widens."""
    def __init__(self, fw):
        self.fw, self.dx, self.parts = fw, fw - 3840, []

    def raw(self, svg):
        self.parts.append(svg)

    def bg(self, svg):
        self.parts.append(f'<g transform="scale({self.fw / 3840:.5f} 1)">{svg}</g>')

    def at(self, x, svg):
        self.parts.append(f'<g transform="translate({self.dx * x / 3840:.1f} 0)">{svg}</g>')


def defs_common():
    return f"""
  <filter id="glow" x="-60%" y="-60%" width="220%" height="220%">
    <feGaussianBlur stdDeviation="28"/>
  </filter>
  <filter id="glowS" x="-60%" y="-60%" width="220%" height="220%">
    <feGaussianBlur stdDeviation="12"/>
  </filter>
  <filter id="haze" x="-50%" y="-50%" width="200%" height="200%">
    <feGaussianBlur stdDeviation="140"/>
  </filter>
  <linearGradient id="markgrad" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="{MAUVE}"/>
    <stop offset="1" stop-color="{BLUE}"/>
  </linearGradient>
"""


def mark(cx, base, h):
    """The starch mark as a neon tube: two open strokes, apex at cx."""
    s = h / 580.0
    def p(pts):
        return "M " + " L ".join(f"{(x - 600) * s + cx:.1f},{(y - 880) * s + base:.1f}" for x, y in pts)
    outer = p([(210, 880), (600, 300), (990, 880)])
    inner = p([(405, 880), (600, 590), (795, 880)])
    sw = 96 * s
    out = []
    for d in (outer, inner):
        common = 'fill="none" stroke-linecap="round" stroke-linejoin="round"'
        out.append(f'<path d="{d}" {common} stroke="{DEEP}" stroke-width="{sw * 2.6:.1f}" opacity="0.85" filter="url(#glow)"/>')
        out.append(f'<path d="{d}" {common} stroke="{MAUVE}" stroke-width="{sw * 1.5:.1f}" opacity="0.6" filter="url(#glowS)"/>')
        out.append(f'<path d="{d}" {common} stroke="url(#markgrad)" stroke-width="{sw:.1f}"/>')
        out.append(f'<path d="{d}" {common} stroke="#f2feff" stroke-width="{sw * 0.3:.1f}" opacity="0.9"/>')
    return "\n".join(out)


def sparkle(x, y, r, color, op=1.0):
    return (f'<path d="M {x},{y - r} Q {x},{y} {x + r},{y} Q {x},{y} {x},{y + r} '
            f'Q {x},{y} {x - r},{y} Q {x},{y} {x},{y - r} Z" fill="{color}" opacity="{op}"/>')


def ball(gid, cx, cy, r, light, mid, dark, glow, craters=(), crater=None, bands=False, ring=None):
    """A cartoon planet or moon: lit from the upper left, outlined, glowing."""
    g = [f'<defs><radialGradient id="{gid}" cx="0.35" cy="0.3" r="0.8"><stop offset="0" stop-color="{light}"/>'
         f'<stop offset="0.55" stop-color="{mid}"/><stop offset="1" stop-color="{dark}"/></radialGradient>'
         f'<clipPath id="{gid}c"><circle cx="{cx}" cy="{cy}" r="{r}"/></clipPath></defs>']
    rw = r * 0.12
    if ring:
        g.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{r * 1.9:.0f}" ry="{r * 0.42:.0f}" transform="rotate(-15 {cx} {cy})" '
                 f'fill="none" stroke="{ring}" stroke-width="{rw:.0f}"/>')
    g.append(f'<circle cx="{cx}" cy="{cy}" r="{r * 1.15:.0f}" fill="{glow}" opacity="0.55" filter="url(#glowS)"/>')
    g.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{gid})" stroke="{INK}" stroke-width="{max(6, r * 0.08):.0f}"/>')
    if bands:
        g.append(f'<g clip-path="url(#{gid}c)" transform="rotate(-15 {cx} {cy})">'
                 + "".join(f'<rect x="{cx - r}" y="{cy + o * r:.0f}" width="{2 * r}" height="{r * 0.16:.0f}" fill="#ffffff" opacity="{op}"/>'
                           for o, op in [(-0.5, 0.25), (-0.1, 0.15), (0.3, 0.2)]) + '</g>')
    for dx, dy, cr in craters:
        g.append(f'<circle cx="{cx + dx * r / 105:.0f}" cy="{cy + dy * r / 105:.0f}" r="{cr * r / 105:.0f}" fill="{crater}" opacity="0.55"/>')
    a = r * 0.75
    g.append(f'<path d="M {cx - a:.0f},{cy - r * 0.2:.0f} A {a:.0f} {a:.0f} 0 0 1 {cx - r * 0.15:.0f},{cy - a:.0f}" fill="none" '
             f'stroke="#ffffff" stroke-width="{max(5, r * 0.09):.0f}" stroke-linecap="round" opacity="0.7"/>')
    if ring:
        g.append(f'<path d="M {cx - r * 1.9:.0f},{cy} A {r * 1.9:.0f} {r * 0.42:.0f} 0 0 0 {cx + r * 1.9:.0f},{cy}" '
                 f'transform="rotate(-15 {cx} {cy})" fill="none" stroke="{ring}" stroke-width="{rw:.0f}" stroke-linecap="round"/>')
    return "".join(g)


# ── orbit ────────────────────────────────────────────────────────────────────
def orbit(rnd, S):
    S.raw("""<defs>""" + defs_common() + f"""
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#040820"/>
    <stop offset="0.55" stop-color="#0a1a52"/>
    <stop offset="1" stop-color="#123a8c"/>
  </linearGradient>
  <radialGradient id="planet" cx="0.35" cy="0.3" r="0.8">
    <stop offset="0" stop-color="#9fd8ff"/>
    <stop offset="0.5" stop-color="{BLUE}"/>
    <stop offset="1" stop-color="#1a3a9e"/>
  </radialGradient>
  <radialGradient id="moonP" cx="0.35" cy="0.3" r="0.8">
    <stop offset="0" stop-color="#ffb3ec"/>
    <stop offset="0.6" stop-color="{PINK}"/>
    <stop offset="1" stop-color="#9c1f86"/>
  </radialGradient>
  <linearGradient id="ground" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#1b3f9e"/>
    <stop offset="1" stop-color="#081640"/>
  </linearGradient>
  <linearGradient id="tail" x1="1" y1="0" x2="0" y2="0">
    <stop offset="0" stop-color="{MAUVE}" stop-opacity="0.9"/>
    <stop offset="1" stop-color="{MAUVE}" stop-opacity="0"/>
  </linearGradient>
  <clipPath id="pclip"><circle cx="760" cy="640" r="330"/></clipPath>
</defs>""")
    S.raw(f'<rect width="{S.fw:.0f}" height="2160" fill="url(#sky)"/>')
    # Nebulae: big soft blobs of the theme's accents.
    for cx, cy, rx, ry, c, op in [(2600, 520, 900, 420, PINK, 0.30), (1400, 900, 1000, 500, SAPPHIRE, 0.22),
                                  (3300, 1200, 700, 500, DEEP, 0.45), (500, 1400, 800, 400, "#8a3cff", 0.25)]:
        S.bg(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{c}" opacity="{op}" filter="url(#haze)"/>')
    # Stars, and a few cartoon twinkles.
    for _ in range(int(420 * S.fw / 3840)):
        x, y = rnd.uniform(0, S.fw), rnd.uniform(0, 1750)
        r = rnd.choice([1.6, 2.2, 2.8, 3.5, 4.5])
        c = rnd.choice(["#ffffff", "#ffffff", TEXT, "#cfe9ff"])
        S.raw(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r}" fill="{c}" opacity="{rnd.uniform(0.5, 1):.2f}"/>')
    for x, y, r, c in [(1650, 300, 34, TEXT), (2280, 180, 24, YELLOW), (3560, 860, 30, TEXT), (300, 260, 26, YELLOW),
                       (2050, 1180, 22, MAUVE), (1180, 1350, 28, "#ffffff"), (3700, 300, 20, PINK)]:
        S.at(x, f'<g filter="url(#glowS)">{sparkle(x, y, r * 1.6, c, 0.8)}</g>' + sparkle(x, y, r, c))
    # Comet.
    S.at(2700, f'<g transform="rotate(-20 2700 260)"><rect x="2150" y="246" width="560" height="28" rx="14" fill="url(#tail)"/>'
             f'<circle cx="2710" cy="260" r="34" fill="{MAUVE}" filter="url(#glowS)"/><circle cx="2710" cy="260" r="20" fill="#ffffff"/></g>')
    # Ringed planet: back of the ring, the planet, its bands, then the front.
    o = []
    ring = f'cx="760" cy="640" rx="620" ry="130" fill="none" transform="rotate(-18 760 640)"'
    o.append(f'<ellipse {ring} stroke="{ORANGE}" stroke-width="60"/>')
    o.append(f'<circle cx="760" cy="640" r="360" fill="{SAPPHIRE}" opacity="0.5" filter="url(#glow)"/>')
    o.append(f'<circle cx="760" cy="640" r="330" fill="url(#planet)" stroke="{INK}" stroke-width="12"/>')
    o.append('<g clip-path="url(#pclip)" transform="rotate(-18 760 640)">'
             f'<rect x="300" y="520" width="900" height="46" fill="#ffffff" opacity="0.22"/>'
             f'<rect x="300" y="610" width="900" height="70" fill="{DEEP}" opacity="0.35"/>'
             f'<rect x="300" y="740" width="900" height="34" fill="#ffffff" opacity="0.18"/>'
             f'<rect x="300" y="820" width="900" height="60" fill="{DEEP}" opacity="0.3"/></g>')
    o.append('<path d="M 560,460 A 260 260 0 0 1 820,360" fill="none" stroke="#ffffff" stroke-width="22" stroke-linecap="round" opacity="0.75"/>')
    o.append(f'<path d="M 140,640 A 620 130 0 0 0 1380,640" transform="rotate(-18 760 640)" fill="none" stroke="{ORANGE}" stroke-width="60" stroke-linecap="round"/>')
    o.append(f'<path d="M 140,640 A 620 130 0 0 0 1380,640" transform="rotate(-18 760 640)" fill="none" stroke="{YELLOW}" stroke-width="14" opacity="0.8"/>')
    S.at(760, "".join(o))
    o = []
    # Small pink moon with craters.
    o.append(f'<circle cx="3180" cy="430" r="150" fill="{PINK}" opacity="0.55" filter="url(#glow)"/>')
    o.append(f'<circle cx="3180" cy="430" r="130" fill="url(#moonP)" stroke="{INK}" stroke-width="10"/>')
    for cx, cy, r in [(3140, 390, 26), (3230, 470, 18), (3130, 490, 12), (3235, 380, 10)]:
        o.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#9c1f86" opacity="0.55"/>')
    o.append('<path d="M 3090,350 A 110 110 0 0 1 3170,312" fill="none" stroke="#ffffff" stroke-width="12" stroke-linecap="round" opacity="0.7"/>')
    S.at(3180, "".join(o))
    # More worlds across the middle: a cratered orange moon, a small ringed
    # teal planet, a banded purple one further off, and a little blue moonlet.
    S.at(1880, ball("mOr", 1880, 560, 105, "#fff0b3", ORANGE, "#c45f00", ORANGE,
                    craters=[(-35, -25, 24), (38, 30, 16), (-20, 45, 11), (40, -40, 9)], crater="#b85a00"))
    S.at(2330, ball("mTe", 2330, 900, 62, "#d6fff7", TEAL, "#0a8f86", TEAL, ring=PINK))
    S.at(1450, ball("mPu", 1450, 1060, 78, "#e4d4ff", "#9d5cff", "#4b1f99", "#9d5cff", bands=True))
    S.at(1290, ball("mBl", 1290, 320, 38, "#e0f6ff", SAPPHIRE, "#1a66ff", SAPPHIRE))
    # The moon's horizon, and the mark standing on it.
    S.bg(f'<ellipse cx="1920" cy="2700" rx="3000" ry="900" fill="{DEEP}" opacity="0.6" filter="url(#glow)"/>')
    S.bg(f'<ellipse cx="1920" cy="2700" rx="2900" ry="860" fill="url(#ground)" stroke="{MAUVE}" stroke-width="10"/>')
    for cx, cy, rx in [(700, 2000, 150), (1250, 1940, 80), (2200, 1960, 110), (3400, 2040, 170), (1700, 2100, 60)]:
        S.at(cx, f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{rx * 0.32:.0f}" fill="#081640" stroke="#2a5bd0" stroke-width="6"/>')
    S.at(2880, f'<ellipse cx="2880" cy="1880" rx="520" ry="70" fill="{MAUVE}" opacity="0.35" filter="url(#glow)"/>' + mark(2880, 1880, 640))


# ── reef ─────────────────────────────────────────────────────────────────────
def jelly(x, y, w, color, light, rnd, face=False, tilt=0):
    h = w * 0.85
    g = [f'<g transform="translate({x} {y}) rotate({tilt})">']
    for i in range(5):
        tx = -w * 0.7 + i * w * 0.35
        amp = w * 0.18
        L = w * rnd.uniform(1.6, 2.4)
        d = (f"M {tx:.0f},0 C {tx + amp:.0f},{L * 0.25:.0f} {tx - amp:.0f},{L * 0.5:.0f} {tx:.0f},{L * 0.6:.0f} "
             f"S {tx + amp:.0f},{L * 0.9:.0f} {tx:.0f},{L:.0f}")
        g.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w * 0.07:.0f}" stroke-linecap="round" opacity="0.85"/>')
    bell = (f"M {-w},0 C {-w},{-1.35 * h:.0f} {w},{-1.35 * h:.0f} {w},0 "
            + " ".join(f"Q {w - (k + 0.5) * w / 2:.0f},{h * 0.2:.0f} {w - (k + 1) * w / 2:.0f},0" for k in range(4)) + " Z")
    g.append(f'<path d="{bell}" fill="{color}" opacity="0.7" filter="url(#glow)"/>')
    g.append(f'<path d="{bell}" fill="{color}" stroke="{INK}" stroke-width="{w * 0.05:.0f}" stroke-linejoin="round"/>')
    g.append(f'<path d="M {-w * 0.6:.0f},{-h * 0.5:.0f} Q {-w * 0.45:.0f},{-h * 0.95:.0f} {-w * 0.05:.0f},{-h * 0.98:.0f}" '
             f'fill="none" stroke="{light}" stroke-width="{w * 0.1:.0f}" stroke-linecap="round" opacity="0.85"/>')
    if face:
        for ex in (-w * 0.3, w * 0.3):
            g.append(f'<ellipse cx="{ex:.0f}" cy="{-h * 0.38:.0f}" rx="{w * 0.08:.0f}" ry="{w * 0.11:.0f}" fill="{INK}"/>')
            g.append(f'<circle cx="{ex + w * 0.025:.0f}" cy="{-h * 0.42:.0f}" r="{w * 0.03:.0f}" fill="#ffffff"/>')
        g.append(f'<path d="M {-w * 0.14:.0f},{-h * 0.2:.0f} Q 0,{-h * 0.08:.0f} {w * 0.14:.0f},{-h * 0.2:.0f}" '
                 f'fill="none" stroke="{INK}" stroke-width="{w * 0.04:.0f}" stroke-linecap="round"/>')
    g.append("</g>")
    return "\n".join(g)


def fish(x, y, s, color, fin, flip=False):
    sx = -s if flip else s
    return (f'<g transform="translate({x} {y}) scale({sx} {s})">'
            f'<path d="M -80,0 L -150,-55 L -138,0 L -150,55 Z" fill="{fin}" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
            f'<path d="M -20,-48 Q 10,-95 40,-48 Z" fill="{fin}" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
            f'<ellipse cx="0" cy="0" rx="95" ry="58" fill="{color}" stroke="{INK}" stroke-width="9"/>'
            f'<path d="M -10,-50 Q -30,0 -10,50" fill="none" stroke="{fin}" stroke-width="12" opacity="0.8"/>'
            f'<path d="M -50,-30 Q -10,-55 40,-40" fill="none" stroke="#ffffff" stroke-width="10" stroke-linecap="round" opacity="0.6"/>'
            f'<circle cx="48" cy="-12" r="20" fill="#ffffff" stroke="{INK}" stroke-width="6"/>'
            f'<circle cx="54" cy="-12" r="10" fill="{INK}"/>'
            f'<path d="M 72,18 Q 82,24 90,16" fill="none" stroke="{INK}" stroke-width="6" stroke-linecap="round"/></g>')


def weed(x, base, h, color, rnd):
    amp = rnd.uniform(40, 80)
    d = f"M {x},{base} C {x + amp},{base - h * 0.3:.0f} {x - amp},{base - h * 0.55:.0f} {x},{base - h * 0.7:.0f} S {x + amp},{base - h:.0f} {x + amp * 0.4:.0f},{base - h:.0f}"
    return (f'<path d="{d}" fill="none" stroke="{color}" stroke-width="44" stroke-linecap="round" opacity="0.45" filter="url(#glowS)"/>'
            f'<path d="{d}" fill="none" stroke="{color}" stroke-width="26" stroke-linecap="round"/>')


def coral(x, base, s, color):
    br = [(0, 0, 0, -260), (0, -120, -90, -230), (0, -170, 80, -300), (-90, -230, -130, -320), (80, -300, 60, -380), (0, -260, 20, -360)]
    seg = "".join(f'<path d="M {x + a * s:.0f},{base + b * s:.0f} L {x + c * s:.0f},{base + d * s:.0f}" />' for a, b, c, d in br)
    return (f'<g fill="none" stroke="{INK}" stroke-width="{58 * s:.0f}" stroke-linecap="round">{seg}</g>'
            f'<g fill="none" stroke="{color}" stroke-width="{40 * s:.0f}" stroke-linecap="round">{seg}</g>')


def reef(rnd, S):
    S.raw("<defs>" + defs_common() + f"""
  <linearGradient id="sea" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#16c6ff"/>
    <stop offset="0.35" stop-color="#0b6fd6"/>
    <stop offset="0.75" stop-color="#0a2a7a"/>
    <stop offset="1" stop-color="#050f33"/>
  </linearGradient>
  <linearGradient id="ray" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#e8fbff" stop-opacity="0.5"/>
    <stop offset="1" stop-color="#e8fbff" stop-opacity="0"/>
  </linearGradient>
  <linearGradient id="sand1" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#1c4fb8"/><stop offset="1" stop-color="#0a1f5c"/>
  </linearGradient>
  <linearGradient id="sand2" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#123a94"/><stop offset="1" stop-color="#06123c"/>
  </linearGradient>
</defs>""")
    S.raw(f'<rect width="{S.fw:.0f}" height="2160" fill="url(#sea)"/>')
    # Light from the surface: soft rays fanning down.
    for x0, w0, x1, w1 in [(500, 160, 200, 520), (1200, 120, 1100, 420), (1900, 200, 2050, 600), (2700, 140, 2950, 480), (3400, 180, 3700, 520)]:
        S.bg(f'<path d="M {x0},0 L {x0 + w0},0 L {x1 + w1},1700 L {x1},1700 Z" fill="url(#ray)" opacity="0.55" filter="url(#glowS)"/>')
    # Surface ripple.
    wave = "M 0,70 " + " ".join(f"Q {i * 240 + 120},{40 if i % 2 else 100} {(i + 1) * 240},70" for i in range(16)) + " L 3840,0 L 0,0 Z"
    S.bg(f'<path d="{wave}" fill="#bff3ff" opacity="0.45"/>')
    # Distant silhouettes.
    for x, s, op in [(300, 0.5, 0.25), (3550, 0.45, 0.22)]:
        S.at(x, f'<g opacity="{op}">{fish(x, 900, s, "#0a2a7a", "#0a2a7a")}</g>')
    # Jellyfish.
    S.at(620, jelly(620, 700, 190, PINK, "#ffc2ef", rnd, face=True, tilt=-8))
    S.at(3250, jelly(3250, 520, 150, SAPPHIRE, "#c8f6ff", rnd, face=False, tilt=10))
    S.at(2350, jelly(2350, 300, 95, "#9d5cff", "#dcc6ff", rnd, face=False, tilt=-4))
    # Fish.
    S.at(1500, fish(1500, 520, 1.0, ORANGE, YELLOW))
    S.at(1720, fish(1720, 640, 0.7, YELLOW, ORANGE))
    S.at(2900, fish(2900, 1050, 0.9, PINK, "#ffb3ec", flip=True))
    S.at(1050, fish(1050, 1180, 0.6, TEAL, "#1aa88f", flip=True))
    # Sea floor, two layers.
    S.bg('<path d="M 0,1760 C 600,1660 1100,1800 1700,1720 S 3000,1640 3840,1740 L 3840,2160 L 0,2160 Z" fill="url(#sand2)"/>')
    # Seaweed and coral behind the front dune.
    for x, h, c in [(180, 620, GREEN), (290, 480, TEAL), (1380, 520, GREEN), (3560, 700, TEAL), (3680, 520, GREEN), (2050, 420, TEAL)]:
        S.at(x, weed(x, 1980, h, c, rnd))
    S.at(820, coral(820, 1960, 1.4, PINK))
    S.at(3300, coral(3300, 1990, 1.1, ORANGE))
    S.at(1650, coral(1650, 2000, 0.8, "#9d5cff"))
    # The mark: a glowing rock on the sea floor.
    S.at(2620, f'<ellipse cx="2620" cy="1870" rx="560" ry="80" fill="{MAUVE}" opacity="0.4" filter="url(#glow)"/>' + mark(2620, 1870, 600))
    S.bg('<path d="M 0,1900 C 500,1830 1200,1960 1900,1880 S 3200,1840 3840,1900 L 3840,2160 L 0,2160 Z" fill="url(#sand1)" stroke="#2e6cff" stroke-width="8"/>')
    # Shells and starfish on the front dune.
    S.at(1180, f'<g transform="translate(1180 2010) rotate(-12)"><path d="M 0,-70 L 20,-22 L 70,-22 L 30,8 L 45,58 L 0,28 L -45,58 L -30,8 L -70,-22 L -20,-22 Z" '
             f'fill="{ORANGE}" stroke="{INK}" stroke-width="9" stroke-linejoin="round"/></g>')
    S.at(3050, f'<g transform="translate(3050 2050)"><path d="M -50,20 Q 0,-70 50,20 Z" fill="{PINK}" stroke="{INK}" stroke-width="8" stroke-linejoin="round"/>'
             '<path d="M -25,15 L -8,-30 M 0,15 L 0,-38 M 25,15 L 8,-30" stroke="#ffffff" stroke-width="5" opacity="0.6"/></g>')
    # Bubbles, in columns rising from the reef.
    for bx in (900, 2150, 3350):
        bx += S.dx * bx / 3840
        y = 1750
        while y > 150:
            r = rnd.uniform(10, 34)
            x = bx + rnd.uniform(-60, 60)
            S.raw(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r:.0f}" fill="#bff3ff" fill-opacity="0.12" stroke="#e8fbff" stroke-width="4" opacity="0.8"/>'
                     f'<circle cx="{x - r * 0.35:.0f}" cy="{y - r * 0.35:.0f}" r="{r * 0.22:.0f}" fill="#ffffff" opacity="0.85"/>')
            y -= rnd.uniform(70, 170)
    for _ in range(int(90 * S.fw / 3840)):
        x, y, r = rnd.uniform(0, S.fw), rnd.uniform(100, 1800), rnd.uniform(3, 9)
        S.raw(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r:.1f}" fill="#e8fbff" opacity="{rnd.uniform(0.25, 0.6):.2f}"/>')


def main():
    design, W, H, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    rnd = random.Random(design)
    S = Scene(2160 * W / H)
    {"orbit": orbit, "reef": reef}[design](rnd, S)
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
           f'viewBox="0 0 {S.fw:.1f} 2160">\n' + "\n".join(S.parts) + "\n</svg>\n")
    with open(out, "w") as f:
        f.write(svg)


if __name__ == "__main__":
    main()
