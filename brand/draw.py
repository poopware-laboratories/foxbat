#!/usr/bin/env python3
"""Draw the Foxbat artwork: a MiG-25 seen from above. Writes logo.svg, logo-small.svg and wallpaper.svg."""
import math, random
from pathlib import Path

HERE = Path(__file__).resolve().parent
# Palette shared with Berkut, Foxbat's sibling project.
LINE, SKIN, SHADE, RED, WHITE, FIRE = "#1C2025", "#4A525B", "#3A4048", "#D7262E", "#ECEEF0", "#FF9A2E"

# Right half of the aircraft, nose up. x from the centreline, y downwards; 10 units = 1 metre.
BODY = [(0, 8), (2.5, 22), (7, 40), (10.5, 62), (12, 82), (13, 92),         # radome and nose
        (27, 88), (29, 112), (28, 186), (27, 216), (25, 226), (3, 226), (0, 219)]
WING = [(26, 112), (71, 148), (71, 170), (26, 173)]
TAIL = [(24, 184), (50, 212), (50, 224), (24, 216)]
FIN = [(15, 164), (20, 166), (24, 206), (16, 211)]
INTAKE = [(13, 92), (27, 88), (29, 112), (28, 128), (14, 124)]
CANOPY = [(0, 46), (5, 54), (5.5, 68), (0, 80)]


def path(pts, closed=False):
    # Quadratic curves through midpoints soften every corner a little.
    s = f"M{pts[0][0]:.1f} {pts[0][1]:.1f}"
    for a, b in zip(pts[1:], pts[2:]):
        s += f"Q{a[0]:.1f} {a[1]:.1f} {(a[0]+b[0])/2:.1f} {(a[1]+b[1])/2:.1f}"
    return s + f"L{pts[-1][0]:.1f} {pts[-1][1]:.1f}" + ("Z" if closed else "")


def mirror(p):
    return [(-x, y) for x, y in p]


def flame(x):
    return (f'<path d="M{x-9} 226Q{x-8} 250 {x} 282Q{x+8} 250 {x+9} 226Z" fill="{FIRE}"/>'
            f'<path d="M{x-5} 226Q{x-4} 242 {x} 258Q{x+4} 242 {x+5} 226Z" fill="#FFF1C4"/>')


def poly(pts, fill, sw):
    d = "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + "Z"
    return f'<path d="{d}" fill="{fill}" stroke-width="{sw}"/>'


def jet(stroke=1.3, detail=True, burn=True, mono=None):
    """SVG for the aircraft, centred on 0,0."""
    skin, shade = (mono, mono) if mono else (SKIN, SHADE)
    o = flame(-14) + flame(14) if burn else ""
    for side in (lambda p: p, mirror):
        o += poly(side(TAIL), shade, stroke) + poly(side(WING), skin, stroke)
    if detail:
        for sx in (1, -1):
            o += f'<path d="M{71*sx} 140V178" stroke-width="{stroke+2.6}"/>'                     # wingtip probes
            o += f'<path d="M{30*sx} 160L{70*sx} 162" stroke-width="{stroke*.5}" fill="none"/>'  # flaps
            o += star(50 * sx, 152, 8)
    body = BODY + mirror(BODY[::-1])[1:-1]
    o += poly(body, skin, stroke)
    if detail:
        o += f'<path d="M0 8L2.5 22L6 36H-6L-2.5 22Z" fill="{WHITE}" stroke-width="{stroke*.7}"/>'
        o += poly(CANOPY + mirror(CANOPY[::-1])[1:-1], "url(#glass)", stroke * .8)
        for side in (lambda p: p, mirror):
            o += poly(side(INTAKE), shade, stroke * .8) + poly(side(FIN), shade, stroke * .8)
        o += f'<path d="M0 92V216M-29 136H29M-28 180H28" fill="none" stroke-width="{stroke*.8}" opacity=".55"/>'
        o += f'<path d="M0 8V-5" stroke-width="{stroke*.8}"/>'
        for x in (-14, 14):
            o += f'<path d="M{x-11} 217H{x+11}L{x+9.5} 226H{x-9.5}Z" fill="#6B737C" stroke-width="{stroke*.7}"/>'
    return f'<g transform="translate(0 -120)" stroke="#8A949E" stroke-linejoin="round" stroke-linecap="round">{o}</g>'.replace(
        f'fill="{FIRE}"', f'fill="{FIRE}" stroke="none"').replace('fill="#FFF1C4"', 'fill="#FFF1C4" stroke="none"')


def star(cx, cy, r):
    pts = [(cx + (r if i % 2 == 0 else r * .4) * math.sin(i * math.pi / 5), cy - (r if i % 2 == 0 else r * .4) * math.cos(i * math.pi / 5)) for i in range(10)]
    return f'<path d="M{"L".join(f"{x:.1f} {y:.1f}" for x, y in pts)}Z" fill="{RED}" stroke="#fff" stroke-width="1.2"/>'


def sky(i="sky"):
    return (f'<linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#A9CFF0"/><stop offset=".6" stop-color="#6C9FD0"/><stop offset="1" stop-color="#3A6EA6"/></linearGradient>' + GLASS)


GLASS = '<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9CC8EE"/><stop offset="1" stop-color="#1E3A57"/></linearGradient>'


def logo(small=False):
    j = jet(0 if small else 1.3, not small, False, "#2A2E33" if small else None)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><defs>{sky()}</defs>'
            f'<rect id="tile" width="256" height="256" rx="58" fill="url(#sky)"/>'
            f'<g id="jet" transform="translate(128 128) rotate(45) scale({1 if small else .9})">{j}</g></svg>\n')


def ridge(y, amp, seed, waves):
    rnd = random.Random(seed)
    ks = [(rnd.uniform(0, 6.3), w) for w in waves]
    pts = [(x, y + amp * sum(math.sin(p + x * w / 2560 * 6.28) / (1 + i * .7) for i, (p, w) in enumerate(ks)))
           for x in range(-60, 2640, 40)]
    return pts


def wallpaper():
    rnd = random.Random(25)
    o = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2560 1600" preserveAspectRatio="xMidYMid slice"><defs>'
         '<linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#050B18"/><stop offset=".45" stop-color="#123058"/>'
         '<stop offset=".72" stop-color="#3F79B8"/><stop offset=".86" stop-color="#F0B27A"/><stop offset="1" stop-color="#F7DDB5"/></linearGradient>'
         '<linearGradient id="t" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".75"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>'
         + GLASS + '</defs><rect width="2560" height="1600" fill="url(#s)"/>']
    for _ in range(150):
        o.append(f'<circle cx="{rnd.uniform(0,2560):.0f}" cy="{rnd.uniform(0,620)**1:.0f}" r="{rnd.uniform(.8,2.4):.1f}" fill="#fff" opacity="{rnd.uniform(.2,.8):.2f}"/>')
    for y, amp, seed, col, op in ((1210, 34, 4, "#C98A6A", .55), (1300, 40, 9, "#8E7C92", .7), (1400, 44, 2, "#51688F", .85), (1500, 36, 7, "#22385C", 1)):
        d = path(ridge(y, amp, seed, (2.1, 4.3, 9.2, 15.1)))
        o.append(f'<path d="{d}L2640 1700L-60 1700Z" fill="{col}" opacity="{op}"/>')
    o.append('<g transform="translate(1500 600) rotate(52) scale(2.1)">')
    for x in (-14, 14):
        o.append(f'<path d="M{x-5} 150L{x+5} 150L{x*2.2+16} 1100L{x*2.2-16} 1100Z" fill="url(#t)" opacity=".7"/>')
    o.append(jet(1.3) + "</g></svg>\n")
    return "\n".join(o)


if __name__ == "__main__":
    (HERE / "logo.svg").write_text(logo())
    (HERE / "logo-small.svg").write_text(logo(True))
    (HERE / "wallpaper.svg").write_text(wallpaper())
