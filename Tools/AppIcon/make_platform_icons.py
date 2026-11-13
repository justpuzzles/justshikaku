#!/usr/bin/env python3
"""Mac, Apple TV and Vision Pro icons for Just Shikaku, from the iOS icon.

    python3 Tools/AppIcon/make_icons.py            # the iOS icon first
    python3 Tools/AppIcon/make_platform_icons.py

The iOS icon is a solved 3x3 room: a green 2x2 mat holding a "4", set into
lacquer whose incised grooves finish the partition. That splits into two
layers on its own: Back is the lacquered room with its grooves and the
whispered 3 and 2, Front is the mat, cut from the iOS icon, so on Apple TV
and Vision Pro the mat lifts off the floor as the icon tilts.

* Mac: the rounded tile is part of the artwork (824px on a 1024 canvas,
  radius 22.37%), written as mac-*.png into AppIcon.appiconset.
* Apple TV: 5:3 layered stacks plus Top Shelf images, never masked; the room
  stays inside 90% of the height because tvOS crops as the icon tilts.
* Vision Pro: cut into a circle; the room's corners would fall outside it,
  so the room is drawn at 72%.

Requires Pillow and the fonts make_icons.py uses.
"""
import json
import math
import os
import pathlib
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import make_icons as icon  # noqa: E402

ROOT = HERE.parents[1]
ASSETS = ROOT / "Shikaku/Assets.xcassets"
SOURCE = ASSETS / "AppIcon.appiconset/AppIcon.png"
INFO = {"author": "xcode", "version": 1}
ORDER = ["Front", "Back"]
FONT = os.path.join(icon.FONTS, "YoungSerif-Regular.ttf")

# The iOS icon's room, in its 1024 canvas (make_icons.incised_partition).
INSET = 64
UNIT = (1024 - 2 * INSET) / 3
FULL = None


def ground(width, height, art, left):
    """Lacquer warming toward a lamp over the room's upper left, at any
    aspect: the iOS gradient, re-centred on where the room sits."""
    small_w, small_h = max(8, width // 8), max(8, height // 8)
    img = Image.new("RGB", (small_w, small_h))
    px = img.load()
    cx = (left + art * 0.42) / width * small_w
    cy = ((height - art) / 2 + art * 0.34) / height * small_h
    maxd = math.hypot(art / width * small_w, art / height * small_h) * 0.72
    for y in range(small_h):
        for x in range(small_w):
            t = min(1.0, math.hypot(x - cx, y - cy) / maxd)
            t = t * t * (3 - 2 * t)
            px[x, y] = tuple(int(icon.LACQ_MID[i] + (icon.LACQ_EDGE[i] - icon.LACQ_MID[i]) * t)
                             for i in range(3))
    return img.resize((width, height), Image.BICUBIC)


def back(width, height, art, left=None):
    """The room without its mat: grooves and the whispered 3 and 2."""
    left = (width - art) // 2 if left is None else left
    top = (height - art) // 2
    image = ground(width, height, art, left)
    draw = ImageDraw.Draw(image)
    k = art / 1024
    x0, y0 = left + INSET * k, top + INSET * k
    u = UNIT * k
    w = max(1, round(7 * k))
    draw.rectangle([x0, y0, x0 + 3 * u, y0 + 3 * u], outline=icon.INCISED, width=w)
    draw.line([(x0 + 2 * u, y0), (x0 + 2 * u, y0 + 3 * u)], fill=icon.INCISED, width=w)
    draw.line([(x0, y0 + 2 * u), (x0 + 2 * u, y0 + 2 * u)], fill=icon.INCISED, width=w)
    font = ImageFont.truetype(FONT, size=max(6, round(72 * k)))
    for glyph, cx, cy in (("3", x0 + 2.5 * u, y0 + 1.5 * u), ("2", x0 + u, y0 + 2.5 * u)):
        box = draw.textbbox((0, 0), glyph, font=font)
        draw.text((cx - (box[2] - box[0]) / 2 - box[0], cy - (box[3] - box[1]) / 2 - box[1]),
                  glyph, font=font, fill=icon.INCISED)
    return image


def front(width, height, art, left=None):
    """The mat alone, cut from the iOS icon, where it sits in the room."""
    left = (width - art) // 2 if left is None else left
    top = (height - art) // 2
    lo, hi = INSET, round(INSET + 2 * UNIT) + 1
    mat = FULL.crop((lo, lo, hi, hi))
    k = art / 1024
    size = round((hi - lo) * k)
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    canvas.paste(mat.resize((size, size), Image.LANCZOS).convert("RGBA"),
                 (round(left + lo * k), round(top + lo * k)))
    return canvas


def layer(name, width, height, art):
    return back(width, height, art) if name == "Back" else front(width, height, art)


def write_json(path, obj):
    path.mkdir(parents=True, exist_ok=True)
    (path / "Contents.json").write_text(json.dumps(obj, indent=2) + "\n")


def write_stack(root, scales, width, height, art, idiom, solid=False):
    ext = "solidimagestacklayer" if solid else "imagestacklayer"
    write_json(root, {"info": INFO, "layers": [{"filename": f"{n}.{ext}"} for n in ORDER]})
    for name in ORDER:
        folder = root / f"{name}.{ext}"
        write_json(folder, {"info": INFO})
        images = []
        (folder / "Content.imageset").mkdir(parents=True, exist_ok=True)
        for scale in scales:
            filename = f"{name.lower()}.png" if solid else f"{name.lower()}@{scale}.png"
            layer(name, width * scale, height * scale, art * scale).save(folder / "Content.imageset" / filename)
            images.append({"filename": filename, "idiom": idiom, "scale": "2x" if solid else f"{scale}x"})
        write_json(folder / "Content.imageset", {"images": images, "info": INFO})


def top_shelf(width, height):
    art = int(height * 0.86)
    left = int(width * 0.36 - art / 2)
    image = back(width, height, art, left).convert("RGBA")
    image.alpha_composite(front(width, height, art, left))
    return image.convert("RGB")


def tv():
    root = ASSETS / "TVAppIcon.brandassets"
    shutil.rmtree(root, ignore_errors=True)
    write_json(root, {"info": INFO, "assets": [
        {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
        {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
        {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
        {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
    ]})
    write_stack(root / "App Icon - App Store.imagestack", [1], 1280, 768, int(768 * 0.9), "tv")
    write_stack(root / "App Icon.imagestack", [1, 2], 400, 240, int(240 * 0.9), "tv")
    for name, width, stem in (("Top Shelf Image", 1920, "top-shelf"), ("Top Shelf Image Wide", 2320, "top-shelf-wide")):
        folder = root / f"{name}.imageset"
        folder.mkdir(parents=True, exist_ok=True)
        images = []
        for scale in (1, 2):
            top_shelf(width * scale, 720 * scale).save(folder / f"{stem}@{scale}.png")
            images.append({"filename": f"{stem}@{scale}.png", "idiom": "tv", "scale": f"{scale}x"})
        write_json(folder, {"images": images, "info": INFO})
    print(f"wrote {root.name}")


def vision():
    root = ASSETS / "VisionAppIcon.solidimagestack"
    shutil.rmtree(root, ignore_errors=True)
    write_stack(root, [1], 1024, 1024, int(1024 * 0.72), "vision", solid=True)
    print(f"wrote {root.name}")


MAC_SLOTS = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]


def mac():
    flat = FULL.convert("RGBA")
    folder = ASSETS / "AppIcon.appiconset"
    for px in sorted({s * k for s, k in MAC_SLOTS}):
        big = px * 4
        tile = round(big * 824 / 1024)
        mask = Image.new("L", (tile, tile), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, tile - 1, tile - 1], radius=tile * 0.2237, fill=255)
        canvas = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        canvas.paste(flat.resize((tile, tile), Image.LANCZOS), ((big - tile) // 2,) * 2, mask)
        canvas.resize((px, px), Image.LANCZOS).save(folder / f"mac-{px}.png")
    contents = json.loads((folder / "Contents.json").read_text())
    contents["images"] = [i for i in contents["images"] if i.get("idiom") != "mac"] + [
        {"filename": f"mac-{s * k}.png", "idiom": "mac", "scale": f"{k}x", "size": f"{s}x{s}"} for s, k in MAC_SLOTS]
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    print("wrote mac icons into AppIcon.appiconset")


if __name__ == "__main__":
    FULL = Image.open(SOURCE).convert("RGB")
    tv()
    vision()
    mac()
