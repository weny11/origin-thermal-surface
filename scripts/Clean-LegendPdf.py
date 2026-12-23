"""Filter only Origin's text-adjacent overbar strokes in a fresh one-page proof."""
import re
import sys
import zlib
from pathlib import Path

# Origin 2024 places a line immediately after restoring each text run's local
# transform. Its length includes trailing spaces. Keep the text operators intact.
STROKE = re.compile(
    rb"1 0 0 1 ([-.\d]+) ([-.\d]+) cm\s+1 0 0 -1 0 0 cm\s+"
    rb"[^()]{0,150}?BT\s+/\w+ ([.\d]+) Tf\s+(?:(?!\bET\b).)*?ET\s+Q\s+"
    rb"(([.\d]+) w\s+0 J\s+([-.\d]+) ([-.\d]+) m\s+([-.\d]+) ([-.\d]+) l\s+S\b)", re.S)


def clean(data, bounds, titles=()):
    left, top, right, bottom = bounds
    count = 0

    def replace(m):
        nonlocal count
        x, y, em, width, x1, y1, x2, y2 = map(float, m.group(1, 2, 3, 5, 6, 7, 8, 9))
        legend = left-2 <= x1 < x2 <= right+.55*em and top-.2*em <= y1 < y <= bottom+.2*em
        horizontal = abs(x-x1) < .3 and abs(y1-y2) < .2 and .7*em < y-y1 < 1.14*em and x2 > x1
        vertical = abs(y-y1) < .3 and abs(x1-x2) < .2 and .7*em < x-x1 < 1.14*em and y2 < y1
        # Origin draws the same decoration on bottom and rotated left axis titles.
        # Require an exact match to a plain-text title read back from this page.
        chunks = re.findall(rb"\(((?:\\.|[^()\\])*)\) Tj", m[0])
        literal = re.sub(rb"\\([()\\]|[0-7]{1,3})",
                         lambda a: bytes([int(a[1], 8) % 256]) if a[1].isdigit() else a[1],
                         b"".join(chunks)).decode("latin1")
        title = literal and literal in titles and (horizontal or vertical)
        if .055*em < width < .1*em and ((legend and horizontal) or title):
            count += 1
            return m[0][:-len(m[4])]
        return m[0]

    return STROKE.sub(replace, data), count


def filter_pdf(raw, bounds, titles=()):
    # Only the classic, single page xref produced by expGraph is supported.
    start = int(re.search(rb"startxref\s+(\d+)\s+%%EOF\s*$", raw)[1])
    table, trailer = raw[start:].split(b"trailer", 1)
    if not table.startswith(b"xref\n0 ") or b"/Prev" in trailer:
        raise ValueError("Unsupported xref")
    rows = table.splitlines()[2:]
    offsets = [int(r[:10]) for r in rows]
    if any(b" n " not in row for row in rows[1:]) or len(rows) != int(table.split()[2]):
        raise ValueError("Unsupported xref entries")
    order = sorted(range(1, len(rows)), key=offsets.__getitem__)
    objects = {n: raw[offsets[n]:end] for n, end in
               zip(order, [offsets[j] for j in order[1:]] + [start])}
    pages = [obj for obj in objects.values() if re.search(rb"/Type\s*/Page\b", obj[:180])]
    page, = pages
    n = int(re.search(rb"/Contents\s+(\d+) 0 R", page)[1])
    header, stream = objects[n].split(b"stream\n", 1)
    size = int(re.search(rb"/Length\s+(\d+) 0 R", header)[1])
    if b"/FlateDecode" not in header or not objects[size].startswith(b"%d 0 obj" % size):
        raise ValueError("Unsupported stream")
    data = zlib.decompress(stream)
    result, count = clean(data, bounds, titles)
    if not count:
        return raw, 0
    packed = zlib.compress(result)
    objects[n] = header + b"stream\n" + packed + b"\nendstream\nendobj\n"
    objects[size] = b"%d 0 obj\n%d\nendobj\n" % (size, len(packed))
    out = bytearray(raw[:offsets[order[0]]])
    for i in order:
        rows[i] = b"%010d 00000 n " % len(out)
        out.extend(objects[i])
    new_start = len(out)
    out.extend(b"xref\n0 %d\n" % len(rows) + b"\n".join(rows) + b"\ntrailer")
    out.extend(trailer.split(b"startxref")[0] + b"startxref\n%d\n%%%%EOF\n" % new_start)
    return out, count


if __name__ == "__main__":
    source, destination, *box = sys.argv[1:]
    bounds = tuple(map(float, box[:4]))
    output, removed = filter_pdf(Path(source).read_bytes(), bounds, box[4:])
    if removed:
        if filter_pdf(output, bounds, box[4:])[1]:
            raise ValueError("Residual lines")
        with Path(destination).open("xb") as file:
            file.write(output)
    print(removed)
