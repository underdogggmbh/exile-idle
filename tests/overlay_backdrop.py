#!/usr/bin/env python3
"""Puts the overlay pictures from tests/screenshot_overlay.gd on a stand-in for PoE2's screen.

The stand-in is only shapes: a dark ground, a life globe, a mana globe, a skill bar and a minimap, where PoE2
has them, so the pictures show how much room the overlay takes and where. Needs Pillow.

    python3 -I tests/overlay_backdrop.py DIR        (DIR holds ov1_hello.png and the others)
Writes DIR/screen_<name>.png for each overlay picture, and DIR/overlay_strip.png with all of them side by side.
"""
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

W, H = 1280, 720
# Where the overlay sits on a 1280x720 screen (OverlayWindow._place: 12 px in, a fifth down).
AT = (12, 144)


def stand_in() -> Image.Image:
    rng = random.Random(7)
    img = Image.new("RGBA", (W, H), (28, 24, 22, 255))
    d = ImageDraw.Draw(img)
    for _ in range(260):
        x, y = rng.randrange(W), rng.randrange(H)
        r = rng.randrange(20, 90)
        c = rng.randrange(30, 52)
        d.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=(c + 6, c, c - 6, 255))
    img = img.filter(ImageFilter.GaussianBlur(10))
    d = ImageDraw.Draw(img)
    # A player in the middle, a few monsters.
    d.ellipse((W / 2 - 9, H / 2 - 22, W / 2 + 9, H / 2 + 4), fill=(170, 150, 120, 255))
    for _ in range(6):
        x, y = rng.randrange(380, 900), rng.randrange(160, 520)
        d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=(120, 40, 36, 255))
    # Life and mana globes, flasks and the skill bar, the minimap.
    d.ellipse((24, H - 132, 136, H - 20), fill=(150, 24, 24, 255), outline=(90, 80, 60, 255), width=4)
    d.ellipse((W - 136, H - 132, W - 24, H - 20), fill=(30, 50, 160, 255), outline=(90, 80, 60, 255), width=4)
    for i in range(5):
        d.rectangle((150 + i * 30, H - 60, 174 + i * 30, H - 22), fill=(60, 54, 46, 255), outline=(100, 90, 70, 255))
    for i in range(8):
        d.rectangle((W - 470 + i * 40, H - 64, W - 436 + i * 40, H - 30), fill=(50, 44, 40, 255), outline=(110, 96, 72, 255))
    d.rectangle((W - 230, 12, W - 12, 170), fill=(20, 18, 16, 200), outline=(110, 96, 72, 255), width=2)
    # Buffs at the top left.
    for i in range(4):
        d.rectangle((12 + i * 30, 12, 36 + i * 30, 36), fill=(70, 60, 40, 255), outline=(120, 100, 70, 255))
    return img


def main() -> int:
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    shots = sorted(folder.glob("ov[0-9]*_*.png"))
    if not shots:
        print("no ov*.png in", folder)
        return 1
    base = stand_in()
    for shot in shots:
        overlay = Image.open(shot).convert("RGBA")
        screen = base.copy()
        screen.alpha_composite(overlay, AT)
        out = folder / ("screen_" + shot.name.split("_", 1)[1])
        screen.convert("RGB").save(out)
        print("saved", out)
    pieces = [Image.open(s).convert("RGBA") for s in shots]
    w, h = pieces[0].size
    strip = Image.new("RGBA", ((w + 10) * len(pieces) + 10, h + 20), (20, 22, 28, 255))
    for i, piece in enumerate(pieces):
        tile = base.crop((AT[0], AT[1], AT[0] + w, AT[1] + h)) if AT[1] + h <= H else Image.new("RGBA", (w, h), (30, 26, 24, 255))
        tile = tile.copy()
        tile.alpha_composite(piece)
        strip.paste(tile, (10 + i * (w + 10), 10))
    strip.convert("RGB").save(folder / "overlay_strip.png")
    print("saved", folder / "overlay_strip.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
