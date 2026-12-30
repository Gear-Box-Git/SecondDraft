#!/usr/bin/env python3
"""The program's icon and the picture shown while it starts, drawn here from a few outlines. usage: art/build.sh icon
The mark: the ship as built, white, lying inside the orange line of the draft before it."""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

GAME = Path(__file__).resolve().parent.parent / "game"
SHEET, GRID = (8, 10, 15, 255), (26, 34, 50, 255)
PAPER, INK, COLD, FIRE = (244, 238, 228), (8, 10, 15), (207, 228, 255), (255, 138, 46)
# From above, bow to the right, 1 = half the ship's length. One side; the other is its mirror.
HULL = [(1.0, 0.0), (0.93, 0.07), (0.38, 0.17), (0.30, 0.30), (-0.42, 0.40), (-0.62, 0.33), (-0.62, 0.24), (-0.84, 0.24), (-0.84, 0.0)]
OLD = [(1.20, 0.0), (1.08, 0.17), (0.56, 0.28), (0.40, 0.50), (-0.48, 0.62), (-0.86, 0.50), (-1.10, 0.30), (-1.10, 0.0)]


def both(side):
    return side + [(x, -y) for x, y in reversed(side)]


def put(pts, at, k, turn, off=(0.0, 0.0)):
    c, s = math.cos(turn), math.sin(turn)
    return [(at[0] + ((x + off[0]) * c - (y + off[1]) * s) * k, at[1] + ((x + off[0]) * s + (y + off[1]) * c) * k) for x, y in pts]


def line(d, pts, w, colour):
    pts = pts + pts[:1]
    d.line(pts, fill=colour, width=round(w), joint="curve")
    for x, y in pts:
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=colour)


def mark(d, at, k, turn, line_w, fine):
    """fine 0: a small icon, bare shapes only. 1: decks and guns too."""
    line(d, put(both(OLD), at, k, turn), line_w, FIRE)
    # A dark edge keeps the two apart where they cross.
    line(d, put(both(HULL), at, k, turn), line_w * 1.7, INK)
    d.polygon(put(both(HULL), at, k, turn), fill=PAPER)
    for y in (0.13, -0.13):
        d.polygon(put([(-0.86, y - 0.075), (-0.86, y + 0.075), (-1.0, y + 0.05), (-1.0, y - 0.05)], at, k, turn), fill=COLD)
    if not fine:
        return
    for a, b in (((0.38, 0.17), (0.38, -0.17)), ((-0.12, 0.36), (-0.12, -0.36)), ((-0.62, 0.24), (-0.62, -0.24))):
        d.line(put([a, b], at, k, turn), fill=(150, 156, 166), width=max(1, round(k * 0.012)))
    for x, y, r in ((0.14, 0.0, 0.085), (-0.36, 0.0, 0.105)):
        d.line(put([(x, y), (x + r * 2.6, y)], at, k, turn), fill=INK, width=max(1, round(k * 0.045)))
        cx, cy = put([(x, y)], at, k, turn)[0]
        d.ellipse([cx - r * k, cy - r * k, cx + r * k, cy + r * k], fill=INK)
    for x in (0.02, -0.26, -0.50):
        for y in (0.255, -0.255):
            d.polygon(put([(x - 0.05, y - 0.035), (x + 0.05, y - 0.035), (x + 0.05, y + 0.035), (x - 0.05, y + 0.035)], at, k, turn), fill=FIRE)


def icon(px):
    over = 8 if px < 128 else 4
    n = px * over
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, n - 1, n - 1], n * 0.14, fill=SHEET)
    if px >= 48:
        for i in range(1, 8):
            d.line([(n * i / 8, 0), (n * i / 8, n)], fill=GRID, width=max(1, n // 200))
            d.line([(0, n * i / 8), (n, n * i / 8)], fill=GRID, width=max(1, n // 200))
        whole = Image.new("L", (n, n))
        ImageDraw.Draw(whole).rounded_rectangle([0, 0, n - 1, n - 1], n * 0.14, fill=255)
        im.putalpha(whole)
    mark(d, (n * 0.475, n * 0.525), n * (0.45 if px < 48 else 0.43), math.radians(-45), n * (0.075 if px < 32 else 0.045 if px < 64 else 0.03), px >= 48)
    return im.resize((px, px), Image.LANCZOS)


def splash(w, h):
    over = 2
    im = Image.new("RGB", (w * over, h * over), (3, 4, 6))
    d = ImageDraw.Draw(im)
    step = 50 * over
    for x in range(0, w * over, step):
        d.line([(x, 0), (x, h * over)], fill=(9, 12, 18), width=over)
    for y in range(0, h * over, step):
        d.line([(0, y), (w * over, y)], fill=(9, 12, 18), width=over)
    mark(d, (w * over * 0.5, h * over * 0.40), 270 * over, 0.0, 4 * over, True)
    big = ImageFont.truetype(str(next(GAME.glob("fonts/Barlow-SemiBold.ttf"), GAME / "fonts/Barlow-Medium.ttf")), 92 * over)
    d.text((w * over * 0.5, h * over * 0.735), "Second Draft", font=big, fill=PAPER, anchor="mm")
    return im.resize((w, h), Image.LANCZOS)


def main():
    icon(256).save(GAME / "ui/icon.png")
    sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    # Each size is drawn for itself rather than shrunk, so the small ones stay clear.
    drawn = [icon(s) for s in sizes]
    drawn[-1].save(GAME / "ui/icon.ico", sizes=[(s, s) for s in sizes], append_images=drawn[:-1])
    splash(1600, 900).save(GAME / "ui/splash.png")
    if len(sys.argv) > 1:  # a sheet to look at
        sheet = Image.new("RGB", (900, 300), (120, 120, 120))
        x = 10
        for im in reversed(drawn):
            sheet.paste(im, (x, 20), im)
            x += im.width + 12
        sheet.save(sys.argv[1])


main()
