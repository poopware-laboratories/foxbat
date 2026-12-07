#!/usr/bin/env python3
"""Foxbat's pixel-art wallpapers: a MiG-25 over mountains, at 320x200 with a small palette."""
import io, math, random, re, subprocess
from pathlib import Path
from PIL import Image
import draw

W, H, SCALE = 320, 200, 8
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
JET = ["#14171C", "#2B3038", "#3A4048", "#4A525B", "#66707B", "#8A949E", "#ECEEF0", "#D7262E", "#9CC8EE", "#2E5A86", "#FF9A2E", "#FFF1C4"]
# Sky colours from the top down, then the sun or moon (x, y, radius, colour), then ridges from far to near
# as (height, size, body, lit edge), then whether there are stars, and the cloud colours.
SCENES = {
    "dusk": dict(title="Dusk", sky=["#060A1C", "#0B1433", "#14245A", "#283C82", "#4E5AA0", "#8E6FA8", "#D07F92", "#F2A07A", "#FBCB8A"],
                 sun=(84, 148, 17, "#FFE7B0", "#FFD08A"), stars=90, cloud=("#D98C98", "#A9719F"),
                 ridges=[(152, 10, "#8A5F8E", "#C9839A"), (165, 13, "#5A4A80", "#8A6496"), (179, 11, "#33346A", "#564A86"), (191, 7, "#151B40", "#2B2F62")]),
    "night": dict(title="Night", sky=["#03040D", "#050818", "#080E28", "#0D173C", "#132350", "#1B3264", "#264678"],
                  sun=(70, 48, 13, "#F2F0DC", "#CFCDB8"), stars=190, cloud=("#24406E", "#182C56"), aurora=True,
                  ridges=[(150, 11, "#1C335F", "#3E6391"), (164, 13, "#14254A", "#2B4A78"), (178, 11, "#0D1836", "#1D335C"), (191, 7, "#070D20", "#12203F")]),
    "day": dict(title="Day", sky=["#1B4E9B", "#2762B2", "#3778C6", "#4C90D6", "#68A8E2", "#8CC0EC", "#B4D8F3", "#D8ECF8"],
                sun=None, stars=0, cloud=("#FFFFFF", "#CFE3F3"), snow=True,
                ridges=[(148, 14, "#8FAFCF", "#F4F8FC"), (163, 15, "#6688AE", "#E4EEF7"), (180, 10, "#3E6B5A", "#5B8B70"), (191, 7, "#234A3E", "#37664F")]),
    "dawn": dict(title="Dawn", sky=["#16314F", "#234B6C", "#34688A", "#5489A0", "#85A9AD", "#BFC5AF", "#EBD7A9", "#F8E3B0"],
                 sun=(236, 150, 14, "#FFF8DC", "#FBE7A6"), stars=20, cloud=("#F4DDB4", "#C9BFA9"),
                 ridges=[(152, 10, "#8AA39A", "#C4CDB0"), (165, 13, "#557D80", "#86A597"), (179, 11, "#2C5560", "#4C7B7E"), (191, 7, "#132F3C", "#285059")]),
}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def pick(colors, t, x, y):
    """Colour at t (0 to 1) along a list, dithered between neighbours."""
    t = max(0, min(t, 1)) * (len(colors) - 1)
    i = int(t)
    if i < len(colors) - 1 and (t - i - .5) * 2 + .5 > (BAYER[y % 4][x % 4] + .5) / 16:
        i += 1
    return colors[i]


def ridge(y, amp, seed):
    """Mountains: for each column the height of the land, and how far it is right of its peak."""
    rnd, peaks, x = random.Random(seed), [], -30
    while x < W + 40:
        peaks.append((x, y - amp * rnd.uniform(-.2, 1.9), rnd.uniform(.45, .85)))
        x += rnd.randint(14, 44)
    out, jag = [], 0
    for x in range(W):
        jag = max(-2, min(2, jag + rnd.choice((-1, 0, 0, 1))))
        top, px = min((py + abs(x - px) * m, px) for px, py, m in peaks)
        out.append((round(min(top, y + amp * .8)) + jag, x - px))
    return out


def jet(px, angle):
    """The aircraft, shrunk to px pixels with hard edges and a fixed palette."""
    over, size = 10, px * 10
    body = re.sub(r'<path d="M0 92V216[^>]*/>', "", draw.jet(1.0)).replace('stroke="#8A949E"', 'stroke="#2B3038"')
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="-165 -165 330 330"><defs>{draw.GLASS}</defs>'
           f'<g transform="rotate({angle})">{body}</g></svg>')
    p = subprocess.run(["rsvg-convert", "-w", str(size)], input=svg.encode(), capture_output=True, check=True)
    big = Image.open(io.BytesIO(p.stdout)).convert("RGBA").load()
    pal, out = [rgb(c) for c in JET], Image.new("RGBA", (px, px))
    o = out.load()
    for y in range(px):
        for x in range(px):
            votes, solid = {}, 0
            for dy in range(0, over, 2):
                for dx in range(0, over, 2):
                    r, g, b, a = big[x * over + dx, y * over + dy]
                    if a > 128:
                        solid += 1
                        c = min(pal, key=lambda q: (q[0] - r) ** 2 + (q[1] - g) ** 2 + (q[2] - b) ** 2)
                        # Small details would be outvoted by the grey around them.
                        votes[c] = votes.get(c, 0) + (4 if c == rgb("#D7262E") else 2 if c in (rgb("#ECEEF0"), rgb("#9CC8EE")) else 1)
            if solid >= 11:
                o[x, y] = max(votes, key=votes.get) + (255,)
    # Light from the upper left, shadow on the lower right, and a dark outline.
    fire = {rgb(JET[10]), rgb(JET[11])}
    grey = [rgb(c) for c in JET[1:6]]
    src = out.copy().load()
    solid = lambda x, y: 0 <= x < px and 0 <= y < px and src[x, y][3] > 0 and src[x, y][:3] not in fire
    for y in range(px):
        for x in range(px):
            if solid(x, y):
                c = src[x, y][:3]
                if c in grey:
                    i = grey.index(c)
                    if not solid(x, y - 1):
                        i += 1
                    elif not solid(x, y + 1):
                        i -= 2
                    o[x, y] = grey[max(0, min(i, 4))] + (255,)
            elif src[x, y][3] == 0 and any(solid(x + a, y + b) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                o[x, y] = rgb(JET[0]) + (255,)
    return out


def cloud(p, rnd, x0, y0, w, colors):
    for k in range(w // 5):
        cx, r = x0 + rnd.randrange(w), rnd.randint(2, 5)
        cy = y0 - round(r * .4 * math.sin(math.pi * (cx - x0) / w) * 2)
        for y in range(cy - r, y0 + 1):
            for x in range(cx - r * 2, cx + r * 2 + 1):
                if 0 <= x < W and 0 <= y < H and ((x - cx) / 2) ** 2 + (y - cy) ** 2 <= r * r:
                    p[x, y] = rgb(colors[0] if y < y0 - 1 else colors[1])


def scene(name):
    s, rnd = SCENES[name], random.Random("foxbat " + name)
    im = Image.new("RGB", (W, H))
    p = im.load()
    for y in range(H):
        for x in range(W):
            p[x, y] = rgb(pick(s["sky"], y / 158, x, y))
    for _ in range(s["stars"]):
        x, y = rnd.randrange(W), int(rnd.random() ** 1.4 * 105)
        c = rnd.choice(["#FFFFFF", "#BFD0F0", "#7E93C4"])
        p[x, y] = rgb(c)
        if rnd.random() < .06 and 1 < x < W - 2 and 1 < y:
            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                p[x + a, y + b] = rgb("#6F86BE")
    if s.get("aurora"):
        for x in range(W):
            for k, (base, col) in enumerate(((96, ["#2FB58A", "#1C7A78", "#1B4A72"]), (74, ["#4C6FC0", "#2F4A94"]))):
                bottom = base + 9 * math.sin(x / 31 + k * 2) + 5 * math.sin(x / 12 + k)
                tall = 26 + 10 * math.sin(x / 7 + k) + 6 * math.sin(x / 3.1)
                for y in range(int(bottom - tall), int(bottom)):
                    t = (bottom - y) / tall
                    if (1 - t) * .75 * (.5 + .5 * math.sin(x / 50 + 1 + k)) > (BAYER[y % 4][x % 4] + .5) / 16:
                        p[x, y] = rgb(col[min(int(t * len(col)), len(col) - 1)])
    if s["sun"]:
        cx, cy, r, c, edge = s["sun"]
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r, cx + r + 1):
                d = math.hypot(x - cx, y - cy)
                if d <= r + .3 and y < H:
                    p[x, y] = rgb(edge if d > r - 1.4 else c)
        if name == "night":
            for x, y, q in ((66, 44, 3), (75, 52, 2), (72, 41, 1), (64, 54, 1)):
                for a in range(-q, q + 1):
                    for b in range(-q, q + 1):
                        if a * a + b * b <= q * q:
                            p[x + a, y + b] = rgb(edge)
    for _ in range(7):
        cloud(p, rnd, rnd.randrange(-20, W), rnd.randrange(116, 146), rnd.randrange(26, 64), s["cloud"])
    # Contrails run from the engines to the lower left, fading by dither.
    jx, jy, angle, size = 204, 72, 52, 92
    a = math.radians(angle)
    for side in (-1, 1):
        for i in range(0, 2300):
            d = 40 + i / 10
            off = side * (5 + d * .016)
            x, y = jx - d * math.sin(a) + off * math.cos(a), jy + d * math.cos(a) + off * math.sin(a)
            wide = 1 + d * .016
            for w in range(-int(wide), int(wide) + 1):
                X, Y = int(x + w * math.cos(a)), int(y + w * math.sin(a))
                if 0 <= X < W and 0 <= Y < H and 1.15 - d / 230 > (BAYER[Y % 4][X % 4] + .5) / 16:
                    p[X, Y] = rgb("#E9EEF6" if name != "night" else "#8FA4CC")
    for k, (y0, amp, body, lit) in enumerate(s["ridges"]):
        land = ridge(y0, amp, f"{name}{k}")
        for x, (top, side) in enumerate(land):
            for y in range(max(top, 0), H):
                depth = y - top
                # The left face catches the light; its lower edge wanders.
                wander = (x * 5 + y * 3) % 7 // 3
                lit_here = side - depth * .35 + wander < 0 and depth < 4 + amp * .75 + wander * 2
                snow = s.get("snow") and k < 2 and depth < 4 + wander
                p[x, y] = rgb(lit if snow or depth == 0 or lit_here and (depth < amp * .6 or (x + y) % 2) else body)
    j = jet(size, angle)
    im.paste(j, (jx - size // 2, jy - size // 2), j)
    return im


def write(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for name in SCENES:
        scene(name).resize((W * SCALE, H * SCALE), Image.NEAREST).save(folder / f"pixel-{name}.png", optimize=True)


def terminal(cols=34):
    """The mark as text for fastfetch: $1 is its light side and $2 its dark one."""
    def outline(d):
        out, x, y, op, toks = [], 0, 0, "", re.findall(r"[MLHVZ]|-?[\d.]+", d)
        while toks:
            if toks[0].isalpha():
                op = toks.pop(0)
                continue
            if op != "V":
                x = float(toks.pop(0))
            if op != "H":
                y = float(toks.pop(0))
            out.append((x, y))
        return out
    half = outline(re.search(r' d="([^"]+)"', (Path(__file__).parent / "mark.svg").read_text())[1])
    left, top, bottom = min(x for x, _ in half), min(y for _, y in half), max(y for _, y in half)
    k = (cols // 2) / (128 - left)              # columns per unit; rows are twice as tall
    rows, over = round((bottom - top) * k / 2), 8
    from PIL import ImageDraw
    im = Image.new("1", (cols // 2 * over, rows * 2 * over))
    ImageDraw.Draw(im).polygon([((x - left) * k * over, (y - top) * rows * 2 * over / (bottom - top)) for x, y in half], fill=1)
    px, n = im.load(), over // 2
    full = lambda x, y: sum(px[x + a, y + b] for a in range(n) for b in range(2 * n)) >= n * n
    # Quarters of a character: upper left 1, upper right 2, lower left 4, lower right 8.
    blocks = " \u2598\u259d\u2580\u2596\u258c\u259e\u259b\u2597\u259a\u2590\u259c\u2584\u2599\u259f\u2588"
    turn = lambda q: (q & 1) << 1 | (q & 2) >> 1 | (q & 4) << 1 | (q & 8) >> 1
    lines = []
    for r in range(rows):
        cells = [sum(full(c * over + (b & 1) * n, r * 2 * over + (b >> 1) * over) << b for b in range(4)) for c in range(cols // 2)]
        lines.append("$1" + "".join(blocks[q] for q in cells) + "$2" + "".join(blocks[turn(q)] for q in reversed(cells)).rstrip())
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    import sys
    write(Path(sys.argv[1]))
