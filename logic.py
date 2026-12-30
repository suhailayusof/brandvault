"""The app's rules, translated from Dart to Python.

expiry.dart, color_palette.dart, colour_match.dart and image_hash.dart
"""
import io
import math
import os
import re
from datetime import date, datetime
from zoneinfo import ZoneInfo

from PIL import Image


def timezone():
    return ZoneInfo(os.environ.get("APP_TIMEZONE", "Asia/Kuala_Lumpur"))


def now():
    return datetime.now(timezone())


def today():
    return now().date()


def parse_date(text):
    try:
        return date.fromisoformat(str(text)[:10])
    except ValueError:
        return None


# ---------------------------------------------------------------- expiry
def expiry_of(text, soon_days=30):
    """Returns {state, days, label}. state is none, valid, soon or expired."""
    day = parse_date(text) if text else None
    if day is None:
        return {"state": "none", "days": 0, "label": ""}
    days = (day - today()).days
    if days < 0:
        label = "Expired yesterday" if days == -1 else f"Expired {-days} days ago"
        return {"state": "expired", "days": days, "label": label}
    if days == 0:
        label = "Expires today"
    elif days == 1:
        label = "Expires tomorrow"
    elif days <= soon_days:
        label = f"Expires in {days} days"
    else:
        return {"state": "valid", "days": days, "label": "Valid"}
    return {"state": "soon", "days": days, "label": label}


# ---------------------------------------------------------------- colours
FAMILY_SWATCH = {
    "red": "#D32F2F", "orange": "#F57C00", "yellow": "#FBC02D", "green": "#388E3C",
    "teal": "#00897B", "blue": "#1976D2", "purple": "#7B1FA2", "pink": "#EC407A",
    "brown": "#795548", "black": "#212121", "white": "#FFFFFF", "grey": "#9E9E9E",
}
COLOUR_TOLERANCE = 18


def colour_family(r, g, b):
    rf, gf, bf = r / 255, g / 255, b / 255
    mx, mn = max(rf, gf, bf), min(rf, gf, bf)
    delta = mx - mn
    h = 0.0
    if delta:
        if mx == rf:
            h = 60 * (((gf - bf) / delta) % 6)
        elif mx == gf:
            h = 60 * (((bf - rf) / delta) + 2)
        else:
            h = 60 * (((rf - gf) / delta) + 4)
    s = 0 if mx == 0 else delta / mx
    v = mx
    if v < 0.18:
        return "black"
    if s < 0.10 and v > 0.88:
        return "white"
    if s < 0.16:
        return "grey"
    if 15 <= h < 50 and v < 0.62:
        return "brown"
    if h < 15 or h >= 345:
        return "red"
    for limit, name in ((45, "orange"), (70, "yellow"), (165, "green"),
                        (200, "teal"), (260, "blue"), (300, "purple")):
        if h < limit:
            return name
    return "pink"


def _open(data, width):
    """Opens an image and resizes it to the given width, or returns None."""
    try:
        image = Image.open(io.BytesIO(data))
        image = image.convert("RGBA")
        height = max(1, round(image.height * width / image.width))
        return image.resize((width, height), Image.BILINEAR)
    except Exception:  # unsupported (e.g. HEIC) or damaged file
        return None


def extract_palette(data, max_colours=5):
    """Returns (hex_codes, colour_families) or None."""
    image = _open(data, 96)
    if image is None:
        return None
    buckets = {}  # key -> [count, sum_r, sum_g, sum_b]
    total = 0
    raw = image.tobytes()
    for i in range(0, len(raw), 4):
        r, g, b, a = raw[i:i + 4]
        if a < 128:
            continue
        box = buckets.setdefault(((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4), [0, 0, 0, 0])
        box[0] += 1
        box[1] += r
        box[2] += g
        box[3] += b
        total += 1
    if not total:
        return None
    picked = []
    for count, sr, sg, sb in sorted(buckets.values(), key=lambda x: -x[0]):
        if len(picked) >= max_colours or (picked and count < total * 0.01):
            break
        colour = tuple(int(x / count + 0.5) for x in (sr, sg, sb))
        if all(math.dist(colour, other) >= 48 for other in picked):
            picked.append(colour)
    hexes = ["#%02X%02X%02X" % c for c in picked]
    tags = list(dict.fromkeys(colour_family(*c) for c in picked))
    return hexes, tags


def normalise_hex(text):
    s = (text or "").strip().lstrip("#")
    return "#" + s.upper() if re.fullmatch(r"[0-9a-fA-F]{6}", s) else None


def _lab(code):
    def linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    def curve(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116

    r, g, b = (linear(int(code[i:i + 2], 16) / 255) for i in (1, 3, 5))
    fx = curve((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047)
    fy = curve(0.2126729 * r + 0.7151522 * g + 0.0721750 * b)
    fz = curve((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883)
    return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)


def colour_distance(a, b):
    a, b = normalise_hex(a), normalise_hex(b)
    if not a or not b:
        return math.inf
    return math.dist(_lab(a), _lab(b))


def palette_matches(palette, wanted, tolerance=COLOUR_TOLERANCE):
    return any(colour_distance(p, wanted) <= tolerance for p in palette)


def cluster_colours(all_colours, tolerance=10, maximum=24):
    counts = {}
    for raw in all_colours:
        code = normalise_hex(raw)
        if code:
            counts[code] = counts.get(code, 0) + 1
    groups = []  # [colour, count]
    for code, count in sorted(counts.items(), key=lambda x: -x[1]):
        for group in groups:
            if colour_distance(group[0], code) <= tolerance:
                group[1] += count
                break
        else:
            groups.append([code, count])
    return [c for c, _ in sorted(groups, key=lambda x: -x[1])[:maximum]]


# ---------------------------------------------------------------- duplicates
HASH_BITS = 128
DUPLICATE_DISTANCE = 10
SIMILAR_DISTANCE = 20


def image_hash(data):
    """A 128-bit "difference hash" as 32 hex characters, or None."""
    image = _open(data, 90)
    if image is None:
        return None
    w, h = image.size
    raw = image.tobytes()
    lum = []
    for i in range(0, len(raw), 4):
        r, g, b, a = raw[i:i + 4]
        lum.append((0.299 * r + 0.587 * g + 0.114 * b) * a / 255 + 255 * (1 - a / 255))
    grid = [[255.0] * 9 for _ in range(9)]
    for cy in range(9):
        y0 = cy * h // 9
        y1 = max(y0 + 1, (cy + 1) * h // 9)
        for cx in range(9):
            x0 = cx * w // 9
            x1 = max(x0 + 1, (cx + 1) * w // 9)
            values = [lum[y * w + x] for y in range(y0, min(y1, h)) for x in range(x0, min(x1, w))]
            if values:
                grid[cy][cx] = sum(values) / len(values)
    bits = [int(grid[y][x] < grid[y][x + 1]) for y in range(8) for x in range(8)]
    bits += [int(grid[y][x] < grid[y + 1][x]) for y in range(8) for x in range(8)]
    return "%032x" % int("".join(map(str, bits)), 2)


def hash_distance(a, b):
    if len(a) != len(b):
        return HASH_BITS
    try:
        return bin(int(a, 16) ^ int(b, 16)).count("1")
    except ValueError:
        return HASH_BITS


def similarity_percent(distance):
    return int((1 - distance / HASH_BITS) * 100 + 0.5)
