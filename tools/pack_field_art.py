#!/usr/bin/env python3
"""Pack original 3×2 material and prop sheets for the battlefield renderer."""

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageOps


OUTPUT = Path(__file__).resolve().parents[1] / "art" / "battle" / "terrain"
GROUND_SIZE = 192
PROP_SIZE = 256


def swatches(path, mode):
    with Image.open(path) as source:
        sheet = source.convert(mode)
    if sheet.width % 3 or sheet.height % 2:
        raise ValueError(f"Expected a 3×2 grid in {path}")
    width, height = sheet.width // 3, sheet.height // 2
    for row in range(2):
        for column in range(3):
            left, top = column * width, row * height
            yield sheet.crop((left, top, left + width, top + height))


def tileable(swatch):
    swatch = swatch.crop((5, 5, swatch.width - 5, swatch.height - 5))
    tile = swatch.resize((GROUND_SIZE, GROUND_SIZE), Image.Resampling.LANCZOS)
    margin = GROUND_SIZE // 9
    edge = Image.new("L", (GROUND_SIZE, 1))
    edge.putdata([
        round(255 * max(0, 1 - min(x, GROUND_SIZE - 1 - x) / margin) ** 2)
        for x in range(GROUND_SIZE)
    ])
    x_mask = edge.resize(tile.size, Image.Resampling.NEAREST)
    tile = Image.composite(ImageChops.offset(tile, GROUND_SIZE // 2, 0), tile, x_mask)
    y_mask = x_mask.transpose(Image.Transpose.ROTATE_90)
    return Image.composite(ImageChops.offset(tile, 0, GROUND_SIZE // 2), tile, y_mask)


def _pack_ground(sources):
    atlas = Image.new("RGB", (6 * GROUND_SIZE, 3 * GROUND_SIZE))
    for row, source in enumerate(sources):
        for column, swatch in enumerate(swatches(source, "RGB")):
            atlas.paste(tileable(swatch), (column * GROUND_SIZE, row * GROUND_SIZE))
    atlas.save(OUTPUT / "materials.png", optimize=True)


def _pack_props(source):
    atlas = Image.new("RGBA", (3 * PROP_SIZE, 2 * PROP_SIZE))
    for index, swatch in enumerate(swatches(source, "RGBA")):
        bounds = swatch.getchannel("A").point(lambda value: 255 if value > 32 else 0).getbbox()
        if bounds is None:
            raise ValueError(f"Missing prop {index + 1} in {source}")
        artwork = ImageOps.contain(swatch.crop(bounds), (PROP_SIZE - 12,) * 2, Image.Resampling.LANCZOS)
        left = (index % 3) * PROP_SIZE + (PROP_SIZE - artwork.width) // 2
        top = (index // 3 + 1) * PROP_SIZE - artwork.height - 6
        atlas.paste(artwork, (left, top))
    atlas.save(OUTPUT / "landmarks.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("living", type=Path)
    parser.add_argument("worked", type=Path)
    parser.add_argument("wild", type=Path)
    parser.add_argument("props", type=Path)
    inputs = parser.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    _pack_ground((inputs.living, inputs.worked, inputs.wild))
    _pack_props(inputs.props)


if __name__ == "__main__":
    main()
