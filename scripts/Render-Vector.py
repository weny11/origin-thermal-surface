"""Standalone projected vector plate. Uses the checked data, never a screenshot."""
import sys
from pathlib import Path
import json
import math
import zlib

root = Path(sys.argv[1])
cfg = json.loads((root / "scene.json").read_text(encoding="utf-8-sig"))
glyphs = json.loads((root / "glyphs.json").read_text(encoding="utf-8-sig"))
key = cfg["legend"]
width_mm = cfg.get("widthMm", 165)
W, H = (round(key[a] * 1100 / 6432, 3) for a in ("PageW", "PageH"))
side = key["Position"].lower()
dx, dy = {"bottom": (0, 0), "top": (0, 177), "right": (-37, 27), "left": (466, 27)}[
    side
]
xmax, zmin, zmax = cfg["xmax"], cfg["zmin"], cfg["zmax"]
low, high = cfg["powers"]
ink = "#152935"
gray = "#cbd4da"
dark = "#546772"
out = []
vec = []


def f(x):
    return str(round(x, 3))


def path(seq, fill=None, line=None, w=1, dash=None):
    p = " ".join(k + (" " + " ".join(map(f, v)) if v else "") for k, *v in seq)
    d = p.replace("h", "Z")
    da = ' stroke-dasharray="12 7"' if dash else ""
    vec.append(
        f'<path d="{d}" fill="{fill or "none"}" stroke="{line or "none"}" stroke-width="{w}" fill-rule="evenodd"{da}/>'
    )

    def color(c):
        return " ".join(str(round(int(c[k : k + 2], 16) / 255, 5)) for k in (1, 3, 5))

    if fill:
        out.append(color(fill) + " rg")
    if line:
        out.append(color(line) + f" RG {w} w " + ("[12 7] 0 d" if dash else "[] 0 d"))
    out.append(
        " ".join(" ".join(map(f, v)) + " " + k.lower() for k, *v in seq)
        + " "
        + ("B*" if line and fill else "f*" if fill else "S")
    )


def lin(points, c=ink, w=2, dash=False):
    path([("M", *points[0])] + [("L", *q) for q in points[1:]], None, c, w, dash)


def area(points, c):
    path([("M", *points[0])] + [("L", *q) for q in points[1:]] + [("h",)], c)


def label(x, y, s, size=35, c=ink, align="center", angle=0, thick=0.32, halo=0):
    a = math.radians(angle)

    def rot(u, v):
        return (
            x + u * math.cos(a) - v * math.sin(a),
            y + v * math.cos(a) + u * math.sin(a),
        )

    items = []
    total = 0
    sub = 0
    for ch in s:
        if ch in "{}":
            sub = 1 if ch == "{" else 0
            continue
        if ch == " ":
            total += size * 0.256
            continue
        font = "cn" if ch in glyphs["cn"] else "en"
        data = glyphs[font][ch]
        sz = size * (0.7 if sub else 1)
        left = min(q[1] for q in data)
        right = max(q[1] for q in data)
        adv = sz * ((right - left) / 1000 + 0.085) if font != "cn" else sz
        items.append(
            (total + adv / 2, sz / 1000, (left + right) / 2, sz * 0.29 * sub, data)
        )
        total += adv
    offset = {"left": 0, "right": -total, "center": -total / 2}[align]
    ops = []
    for px, scale, cx, base, data in items:
        pts = []
        for code, u, v in data:
            pt = rot(px + offset + (u - cx) * scale, base + v * scale)
            if code & 7 == 3:
                pts.extend(pt)
                if len(pts) == 6:
                    ops.append(("C", *pts))
                    pts = []
            else:
                ops.append(("M" if code & 7 == 0 else "L", *pt))
            if code & 128:
                ops.append(("h",))
    if halo:
        path(ops, "#ffffff", "#ffffff", halo)
    path(ops, c, c, thick)


def marker(x, y, shape, c, r=7):
    if shape == 1:
        area([(x - r, y - r), (x + r, y - r), (x + r, y + r), (x - r, y + r)], c)
    elif shape == 3:
        area(
            [
                (x - r * 1.22, y + r * 0.83),
                (x + r * 1.22, y + r * 0.83),
                (x, y - r * 1.17),
            ],
            c,
        )
    else:
        area(
            [
                (x + r * math.cos(i * math.pi / 18), y + r * math.sin(i * math.pi / 18))
                for i in range(36)
            ],
            c,
        )


# Perspective fitted to the seven visible cube corners at 294°/17°, X length 130.
# y=0 is series 2 in front. y=1 is the reference at the back.
def pos(t, y, z):
    x, h = t / xmax, (z - zmin) / (zmax - zmin)
    d = 1 - 0.135819 * x + 0.199414 * y - 0.067129 * h
    return (
        dx + (243.635 + 405.379 * x + 281.247 * y - 37.254 * h) / d,
        dy + (496.826 + 21.804 * x - 53.382 * y - 412.746 * h) / d,
    )


def grid(a, b, c=gray, w=1):
    lin([pos(*a), pos(*b)], c, w)


def ticks(a, b, step):
    for i in range(round((b - a) / step) + 1):
        v = a + i * step
        if v <= b + step * 1e-7:
            yield 0 if abs(v) < step * 1e-7 else v


for z in ticks(zmin, zmax, cfg["ztick"]):
    grid((0, 0, z), (0, 1, z))
    grid((0, 1, z), (xmax, 1, z))
    x, y = pos(0, 0, z)
    lin([(x - 7, y + 2), (x, y)], ink, 1.6)
    label(x - 18, y + 8, f"{z:g}", 24, align="right")
for t in ticks(0, xmax, cfg["xtick"]):
    grid((t, 1, zmin), (t, 1, zmax))
    grid((t, 1, zmin), (t, 0, zmin))
    x, y = pos(t, 0, zmin)
    lin([(x, y), (x - 6, y + 5)], ink, 1.6)
    label(x + 5, y + 32, f"{t:g}", 24)
for t in (0, xmax):
    grid((t, 1, zmin), (t, 1, zmax), dark, 1.25)
for z in (zmin, zmax):
    grid((0, 0, z), (0, 1, z), dark, 1.25)
    grid((0, 1, z), (xmax, 1, z), dark, 1.25)
grid((0, 0, zmin), (0, 0, zmax), ink, 2)
grid((0, 0, zmin), (xmax, 0, zmin), ink, 2)
grid((xmax, 0, zmin), (xmax, 1, zmin), ink, 2)
for v in (0, 1):
    x, y = pos(xmax, v, zmin)
    lin([(x, y), (x + 9, y + 1)], ink, 1.6)
    label(x + 26, y + 11, str(2 - v), 24, align="left")
label(dx + 116, dy + 325, "温度 (°C)", 29, angle=-90)
label(dx + 472, dy + 631, "时间 (s)", 29)
label(dx + 928, dy + 531, "温度序列", 29)

palette = (root / "Thermal.pal").read_bytes()[24:]
if len(palette) != 1024 or any(palette[3::4]):
    raise ValueError("Expected 256 RGB0 entries in Thermal.pal")


def color(z, factor=1):
    k = round(255 * (z - cfg["min"]) / max(1e-10, cfg["max"] - cfg["min"]))
    k = 4 * max(0, min(255, k))  # RIFF PAL stores RGB and one flag byte
    return "#" + "".join("%02x" % round(factor * c) for c in palette[k : k + 3])


def proj(a, b, u, v):
    t, h, l = [(1 - u) * x + u * y for x, y in zip(a, b)]
    z = l * (1 - v) + h * v
    return (*pos(t, v, z), z)


def tile(a, b, v0, v1):
    n = max(1, math.ceil(140 * max(abs(b[1] - a[1]), abs(b[2] - a[2])) / (zmax - zmin)))
    for i in range(n):
        pts = [
            proj(a, b, u, v)
            for u, v in [(i / n, v0), ((i + 1) / n, v0), ((i + 1) / n, v1), (i / n, v1)]
        ]
        col = color(sum(pt[-1] for pt in pts) / 4)
        path(
            [("M", *pts[0][:2])] + [("L", *pt[:2]) for pt in pts[1:]] + [("h",)],
            col,
            col,
            0.38,
        )


def gridline(a, b):
    lin([a[:2], b[:2]], "#626578", 1.32)


red, black, blue, teal = "#cd3b38", "#101318", "#214a91", "#146d76"
if cfg.get("seriesColors"):
    teal, blue, black, red = cfg["seriesColors"]


def surface(data, front, back, shape1, shape2):
    # Paint in increasing time order so nearer cells hide the far boundary.
    for a, b in zip(data, data[1:]):
        for j in range(17, -1, -1):
            tile(a, b, j / 18, (j + 1) / 18)
        for j in range(1, 6):
            gridline(proj(a, b, 0, j / 6), proj(a, b, 1, j / 6))
        gridline(proj(a, b, 0, 0), proj(a, b, 0, 1))
        gridline(proj(a, b, 1, 0), proj(a, b, 1, 1))
        qa = proj(a, b, 0, 1)[:2]
        qb = proj(a, b, 1, 1)[:2]
        lin([qa, qb], back, 3.6)
        marker(*qa, shape2, back, 6.4)
        marker(*qb, shape2, back, 6.4)
    pts = [proj(a, a, 0, 0)[:2] for a in data]
    lin(pts, front, 4.1)
    for i, (x, y) in enumerate(pts):
        if not (i == 0 and shape1 == 3 and data[0] == cfg["high"][0]):
            marker(x, y, shape1, front, 6.7)
    return pts[-1]


a = surface(cfg["high"], red, black, 2, 1)
b = surface(cfg["low"], blue, teal, 3, 4)
if cfg["callouts"]:
    label(max(dx + 295, a[0] - 46), max(dy + 62, a[1] - 32), f"{high} W", 26, halo=5)
    label(min(dx + 950, b[0] + 60), b[1] + 14, f"{low} W", 26, halo=5)

# Use the same three-column key bounds, symbol assignments and scale as Origin.
x, y, w, h = key["X"] * W, key["Y"] * H, key["W"] * W, key["H"] * H
s = key["Scale"]
if cfg.get("linked"):
    entries = [
        (high, 1, black, "1 孔壁参考温度"),
        (high, 2, red, "2 P{1}、P{2} 平均温度"),
        (low, 4, teal, "1 孔壁参考温度"),
        (low, 3, blue, "2 P{1}、P{2} 平均温度"),
    ]
    stacked = side in ("left", "right")
    for i, (power, shape, tone, text) in enumerate(entries):
        cx = x + w / 2 + (-143 if stacked else -290 + 322 * (i % 2)) * s
        cy = y + h / 2 + (i - 1.5 if stacked else i // 2 - 0.5) * 36 * s
        lin([(cx - 25 * s, cy), (cx + 25 * s, cy)], tone, 3.8 * s)
        marker(cx, cy, shape, tone, 7.8 * s)
        label(cx + 31 * s, cy + 7 * s, f"{power} W  {text}", 21 * s, align="left")
else:
    for frac in (0, 0.312, 1):
        lin(
            [(x, y + frac * h), (x + w, y + frac * h)],
            gray if frac == 0.312 else dark,
            1.35,
        )
    for u, txt in ((0.108, f"{high} W"), (0.313, f"{low} W"), (0.705, "温度序列")):
        label(x + u * w, y + 0.204 * h, txt, 22 * s)
    for j, (txt, shapes, cols) in enumerate(
        [("1   孔壁参考温度", (1, 4), (black, teal)), ("2   P{1}、P{2} 平均温度", (2, 3), (red, blue))]
    ):
        cy = y + (0.484 + 0.33 * j) * h
        for k, sh in enumerate(shapes):
            cx = x + (0.108 + 0.205 * k) * w
            lin([(cx - 25 * s, cy), (cx + 25 * s, cy)], cols[k], 3.8 * s)
            marker(cx, cy, sh, cols[k], 7.8 * s)
        label(x + 0.474 * w, cy + 8 * s, txt, 22 * s, align="left")

svg = (
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{width_mm:g}mm" height="{width_mm*H/W}mm" stroke-linecap="round" stroke-linejoin="round">'
    + "\n".join(vec)
    + "</svg>"
)
(root / "Surface-vector.svg").write_text(svg, encoding="utf8")
scale = width_mm / 25.4 * 72 / W
stream = (f"{scale} 0 0 {-scale} 0 {H*scale} cm 1 J 1 j\n" + "\n".join(out)).encode()
st = zlib.compress(stream, 9)
objs = [
    b"<</Type/Catalog/Pages 2 0 R>>",
    b"<</Type/Pages/Count 1/Kids [3 0 R]>>",
    f"<</Type/Page/Parent 2 0 R/MediaBox [0 0 {W*scale} {H*scale}]/Resources <<>>/Contents 4 0 R>>".encode(),
    b"<</Length %d/Filter/FlateDecode>>\nstream\n" % len(st) + st + b"\nendstream",
]
b = b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n"
refs = []
for i, obj in enumerate(objs):
    refs.append(len(b))
    b += b"%d 0 obj\n" % (i + 1) + obj + b"\nendobj\n"
idx = len(b)
b += b"xref\n0 5\n0000000000 65535 f \n"
for ref in refs:
    b += b"%010d 00000 n \n" % ref
b += b"trailer\n<</Size 5/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n" % idx
(root / "Surface-vector.pdf").write_bytes(b)
