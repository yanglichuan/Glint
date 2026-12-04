#!/usr/bin/env python3
"""Generate a macOS HIG squircle AppIcon.icns and README preview PNG from a source image."""
import math
import os
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


def make_squircle_mask(size: int, margin_ratio: float = 0.095, corner_ratio: float = 0.2237) -> Image.Image:
    """Create a smooth macOS continuous-style rounded-square alpha mask at 4x supersampling."""
    scale = 4
    s = size * scale
    mask = Image.new("L", (s, s), 0)
    draw = ImageDraw.Draw(mask)
    margin = int(round(s * margin_ratio))
    box = [margin, margin, s - margin, s - margin]
    radius = int(round((s - 2 * margin) * corner_ratio))
    draw.rounded_rectangle(box, radius=radius, fill=255)
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def render_macos_icon(src_path: Path, out_1024: Path) -> None:
    size = 1024
    margin_ratio = 0.095
    inner = int(round(size * (1.0 - 2 * margin_ratio)))

    src = Image.open(src_path).convert("RGBA")
    # Center-crop square
    side = min(src.size)
    left = (src.width - side) // 2
    top = (src.height - side) // 2
    src = src.crop((left, top, left + side, top + side))
    src = src.resize((inner, inner), Image.Resampling.LANCZOS)

    # Compose onto 1024x1024 canvas with subtle HIG drop shadow
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = make_squircle_mask(size, margin_ratio=margin_ratio)

    # Drop shadow
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_alpha = mask.point(lambda p: int(p * 0.42))
    shadow.putalpha(shadow_alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=22))
    canvas.alpha_composite(shadow, dest=(0, 14))

    # Clipped artwork
    artwork_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    offset = (size - inner) // 2
    artwork_layer.paste(src, (offset, offset))
    artwork_layer.putalpha(mask)

    # Subtle top specular rim
    rim = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    rim_draw = ImageDraw.Draw(rim)
    m = int(round(size * margin_ratio))
    r = int(round((size - 2 * m) * 0.2237))
    rim_draw.rounded_rectangle([m + 1, m + 1, size - m - 1, size - m - 1], radius=r, outline=(255, 255, 255, 55), width=3)
    artwork_layer = Image.alpha_composite(artwork_layer, rim)

    canvas.alpha_composite(artwork_layer)
    out_1024.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_1024, "PNG")


def build_icns(icon_1024: Path, out_icns: Path) -> None:
    iconset_dir = out_icns.parent / "AppIcon.iconset"
    if iconset_dir.exists():
        shutil.rmtree(iconset_dir)
    iconset_dir.mkdir(parents=True, exist_ok=True)

    base = Image.open(icon_1024).convert("RGBA")
    specs = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]
    for name, px in specs:
        resized = base.resize((px, px), Image.Resampling.LANCZOS)
        resized.save(iconset_dir / name, "PNG")

    subprocess.run(["iconutil", "-c", "icns", str(iconset_dir), "-o", str(out_icns)], check=True)
    shutil.rmtree(iconset_dir)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: make_icon.py <source_image> <out_preview_png> <out_icns>")
        sys.exit(1)
    src = Path(sys.argv[1])
    preview = Path(sys.argv[2])
    icns = Path(sys.argv[3])
    render_macos_icon(src, preview)
    build_icns(preview, icns)
    print(f"Generated {preview} and {icns} ({icns.stat().st_size // 1024} KB)")
