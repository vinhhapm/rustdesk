#!/usr/bin/env python3
"""Regenerate every Vinh Desk icon from the geometry below. Needs Pillow.

Run from anywhere: python3 res/gen_brand.py
"""
import io
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "res"
FLUTTER = ROOT / "flutter"
ANDROID = FLUTTER / "android/app/src/main/res"
IOS = FLUTTER / "ios/Runner/Assets.xcassets/AppIcon.appiconset"

# A monitor whose screen holds a "V", on a 100x100 grid.
FRAME = (12, 16, 88, 72)
FRAME_RADIUS = 11
STROKE = 8
V_POINTS = [(33, 31), (50, 57), (67, 31)]
STAND = (32, 80, 68, 88)
TOP = (124, 58, 237)
BOTTOM = (37, 99, 235)
WHITE = (255, 255, 255)
SS = 4


def mark(size, extent, color):
    """The mark in one colour, spanning `extent` of a transparent square."""
    px = size * SS
    k = px * extent / 76
    offset = px / 2

    def at(x, y):
        return (offset + (x - 50) * k, offset + (y - 52) * k)

    mask = Image.new("L", (px, px), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle([*at(*FRAME[:2]), *at(*FRAME[2:])], FRAME_RADIUS * k,
                        outline=255, width=round(STROKE * k))
    d.rounded_rectangle([*at(*STAND[:2]), *at(*STAND[2:])], 4 * k, fill=255)
    pts = [at(*p) for p in V_POINTS]
    d.line(pts, fill=255, width=round(STROKE * k))
    r = STROKE * k / 2
    for x, y in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (*color, 0))
    out.putalpha(mask)
    return out


def gradient(size):
    g = Image.new("RGB", (2, 2))
    mid = tuple((a + b) // 2 for a, b in zip(TOP, BOTTOM))
    g.putdata([TOP, mid, mid, BOTTOM])
    return g.resize((size, size), Image.BILINEAR,
                    box=(0.5, 0.5, 1.5, 1.5)).convert("RGBA")


def tile(size, radius, extent=0.6):
    img = gradient(size)
    img.alpha_composite(mark(size, extent, WHITE))
    if radius:
        m = Image.new("L", (size * SS, size * SS), 0)
        ImageDraw.Draw(m).rounded_rectangle(
            [0, 0, size * SS - 1, size * SS - 1], radius * size * SS, fill=255)
        img.putalpha(m.resize((size, size), Image.LANCZOS))
    return img


def mac_icon():
    """Apple's grid: an 824px tile with a soft shadow on a 1024px canvas."""
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    body = tile(824, 0.225)
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 76), (100, 110), body.getchannel("A"))
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(10)))
    canvas.alpha_composite(body, (100, 100))
    return canvas


def save_icns(img, path):
    kinds = [("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64),
             ("ic07", 128), ("ic13", 256), ("ic08", 256), ("ic14", 512),
             ("ic09", 512), ("ic10", 1024)]
    chunks = b""
    for kind, size in kinds:
        buf = io.BytesIO()
        img.resize((size, size), Image.LANCZOS).save(buf, "PNG")
        data = buf.getvalue()
        chunks += kind.encode() + struct.pack(">I", len(data) + 8) + data
    path.write_bytes(b"icns" + struct.pack(">I", len(chunks) + 8) + chunks)


def save_ico(img, path, sizes):
    img.save(path, sizes=[(s, s) for s in sizes])


def svg(background):
    grad = ('<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
            f'<stop offset="0" stop-color="#{bytes(TOP).hex()}"/>'
            f'<stop offset="1" stop-color="#{bytes(BOTTOM).hex()}"/>'
            '</linearGradient></defs>')
    if background:
        box, color = "0 0 128 128", "#fff"
        tile_ = '<rect width="128" height="128" rx="28.8" fill="url(#g)"/>'
        group = '<g transform="translate(13.5 11.5) scale(1.01)" '
    else:
        # A gradient on the group would be scaled to each shape, so pin a flat colour.
        box, color, tile_, grad = "10 12 80 80", f"#{bytes(TOP).hex()}", "", ""
        group = "<g "
    x0, y0, x1, y1 = FRAME
    h = STROKE / 2
    sx0, sy0, sx1, sy1 = STAND
    pts = " ".join(f"{x},{y}" for x, y in V_POINTS)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}" '
            f'width="128" height="128">{grad}{tile_}{group}fill="none" '
            f'stroke="{color}" stroke-width="{STROKE}" stroke-linecap="round" '
            f'stroke-linejoin="round"><rect x="{x0 + h:g}" y="{y0 + h:g}" '
            f'width="{x1 - x0 - STROKE}" height="{y1 - y0 - STROKE}" '
            f'rx="{FRAME_RADIUS - h:g}"/><polyline points="{pts}"/>'
            f'<rect x="{sx0}" y="{sy0}" width="{sx1 - sx0}" height="{sy1 - sy0}" '
            f'rx="4" fill="{color}" stroke="none"/></g></svg>\n')


def main():
    icon = tile(1024, 0.225)
    mac = mac_icon()
    icon.save(RES / "icon.png")
    mac.save(RES / "mac-icon.png")
    for name, size in [("32x32", 32), ("64x64", 64), ("128x128", 128),
                       ("128x128@2x", 256)]:
        icon.resize((size, size), Image.LANCZOS).save(RES / f"{name}.png")
    mark(60, 0.8, (26, 26, 26)).save(RES / "mac-tray-dark-x2.png")
    mark(48, 0.98, WHITE).save(RES / "mac-tray-light-x2.png")
    save_ico(icon, RES / "icon.ico", [16, 32, 48, 128, 256])
    save_ico(icon, RES / "tray-icon.ico", [32])
    save_ico(icon, FLUTTER / "windows/runner/resources/app_icon.ico",
             [16, 32, 48, 128, 256])
    save_icns(mac, FLUTTER / "macos/Runner/AppIcon.icns")

    for target in [RES / "logo.svg", RES / "scalable.svg",
                   FLUTTER / "assets/icon.svg"]:
        target.write_text(svg(background=True))
    (RES / "design.svg").write_text(svg(background=False))

    square = tile(1024, 0).convert("RGB")
    for f in IOS.glob("Icon-App-*.png"):
        size = Image.open(f).width
        square.resize((size, size), Image.LANCZOS).save(f)

    for density, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2),
                       ("xxhdpi", 3), ("xxxhdpi", 4)]:
        out = ANDROID / f"mipmap-{density}"
        launcher = round(48 * k)
        icon.resize((launcher, launcher), Image.LANCZOS).save(
            out / "ic_launcher.png")
        tile(launcher, 0.5, 0.52).save(out / "ic_launcher_round.png")
        mark(round(108 * k), 0.4, WHITE).save(out / "ic_launcher_foreground.png")
        mark(round(24 * k), 0.92, WHITE).save(out / "ic_stat_logo.png")
    icon.resize((256, 256), Image.LANCZOS).save(
        ROOT / "fastlane/metadata/android/en-US/images/icon.png")


if __name__ == "__main__":
    main()
