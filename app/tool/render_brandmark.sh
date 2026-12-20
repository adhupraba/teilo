#!/usr/bin/env bash
# Render Teilo's own brandmark PNGs from the geometry in
# app/assets/icon/brandmark.svg.
#
# Requirements: bash and Python 3 (standard library only). No rsvg-convert,
# ImageMagick, Pillow or external assets are required.
#
# Outputs (relative to app/):
#   assets/icon/icon-1024.png   opaque 1024x1024 app icon for iOS/Android
#   assets/icon/foreground.png  transparent 1024x1024 Android adaptive
#                               foreground (T mark inside the safe zone)
#   assets/splash/splash.png    transparent 512x512 splash mark (shown on
#                               the graphite #0B0C0F splash background)
#
# The rasterizer evaluates exact signed-distance coverage for each rounded
# rectangle (anti-aliased over one pixel) and composites the layers in the
# same order as brandmark.svg: graphite tile, white bar, signal stem.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app_dir="$(cd "$script_dir/.." && pwd)"

python3 - "$app_dir" <<'PY'
import math
import pathlib
import struct
import sys
import zlib

APP_DIR = pathlib.Path(sys.argv[1])

GRAPHITE = (0x0B, 0x0C, 0x0F)
PAPER = (0xF1, 0xEE, 0xE6)
SIGNAL = (0xFF, 0x6A, 0x2B)

TILE = (0.0, 0.0, 1024.0, 1024.0, 224.0)
BAR = (224.0, 250.0, 800.0, 390.0, 70.0)
STEM = (442.0, 300.0, 582.0, 860.0, 70.0)


def rounded_rect_distance(x, y, rect):
    x0, y0, x1, y1, radius = rect
    cx = (x0 + x1) / 2.0
    cy = (y0 + y1) / 2.0
    half_w = (x1 - x0) / 2.0 - radius
    half_h = (y1 - y0) / 2.0 - radius
    qx = abs(x - cx) - half_w
    qy = abs(y - cy) - half_h
    outside = math.hypot(max(qx, 0.0), max(qy, 0.0))
    inside = min(max(qx, qy), 0.0)
    return outside + inside - radius


def coverage(x, y, rect, scale):
    distance = rounded_rect_distance(x, y, rect)
    return max(0.0, min(1.0, 0.5 - distance * scale))


def blend(buffer, width, height, rect, color, scale, source_point):
    sr, sg, sb = (channel / 255.0 for channel in color)
    for py in range(height):
        dy = py + 0.5
        for px in range(width):
            dx = px + 0.5
            sx, sy = source_point(dx, dy)
            sa = coverage(sx, sy, rect, scale)
            if sa <= 0.0:
                continue
            index = (py * width + px) * 4
            dr, dg, db, da = buffer[index:index + 4]
            out_a = sa + da * (1.0 - sa)
            if out_a <= 0.0:
                continue
            buffer[index] = (sr * sa + dr * da * (1.0 - sa)) / out_a
            buffer[index + 1] = (sg * sa + dg * da * (1.0 - sa)) / out_a
            buffer[index + 2] = (sb * sa + db * da * (1.0 - sa)) / out_a
            buffer[index + 3] = out_a


def blank(width, height, background=None):
    if background is None:
        return [0.0] * (width * height * 4)
    r, g, b = (channel / 255.0 for channel in background)
    buffer = [0.0] * (width * height * 4)
    for index in range(0, len(buffer), 4):
        buffer[index] = r
        buffer[index + 1] = g
        buffer[index + 2] = b
        buffer[index + 3] = 1.0
    return buffer


def write_png(path, width, height, buffer, opaque):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        row = buffer[y * width * 4:(y + 1) * width * 4]
        for x in range(width):
            index = x * 4
            r = round(row[index] * 255)
            g = round(row[index + 1] * 255)
            b = round(row[index + 2] * 255)
            if opaque:
                raw.extend((r, g, b))
            else:
                a = round(row[index + 3] * 255)
                if a == 0:
                    raw.extend((0, 0, 0, 0))
                else:
                    raw.extend((r, g, b, a))

    def chunk(kind, data):
        return (
            struct.pack(">I", len(data))
            + kind
            + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        )

    color_type = 2 if opaque else 6
    header = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def identity(dx, dy):
    return dx, dy


def scaled(size):
    factor = 1024.0 / size
    return lambda dx, dy: (dx * factor, dy * factor)


def foreground_point(dx, dy):
    scale = 0.62
    return (
        512.0 + (dx - 512.0) / scale,
        555.0 + (dy - 512.0) / scale,
    )


def draw_mark(buffer, width, height, scale, source_point, include_tile):
    if include_tile:
        blend(buffer, width, height, TILE, GRAPHITE, scale, source_point)
    blend(buffer, width, height, STEM, SIGNAL, scale, source_point)
    blend(buffer, width, height, BAR, PAPER, scale, source_point)


icon = blank(1024, 1024, background=GRAPHITE)
draw_mark(icon, 1024, 1024, 1.0, identity, include_tile=False)
write_png(APP_DIR / "assets/icon/icon-1024.png", 1024, 1024, icon, opaque=True)

foreground = blank(1024, 1024)
draw_mark(foreground, 1024, 1024, 0.62, foreground_point, include_tile=False)
write_png(
    APP_DIR / "assets/icon/foreground.png", 1024, 1024, foreground, opaque=False
)

splash = blank(512, 512)
draw_mark(splash, 512, 512, 0.5, scaled(512), include_tile=True)
write_png(
    APP_DIR / "assets/splash/splash.png", 512, 512, splash, opaque=False
)
PY

echo "Rendered app/assets/icon/icon-1024.png, app/assets/icon/foreground.png and app/assets/splash/splash.png"
