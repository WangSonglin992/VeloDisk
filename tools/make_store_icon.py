#!/usr/bin/env python3
"""Build AppGallery store icons from the current VeloDisk icon layers.

AppGallery requires a square 216x216 or 1024x1024 PNG for HarmonyOS 2in1.
The uploaded icon must not contain transparent pixels or baked-in rounded
corners; the store applies its own mask. The layered background is opaque,
so compositing the foreground over it produces a full-bleed square.
"""

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parent.parent
ICON_BUILD = ROOT / 'icon-build'
STORE_ICON = ROOT / 'store' / 'icon'
BASE_SIZE = 1024


def render_icon(size: int) -> Image.Image:
    background = Image.open(ICON_BUILD / 'background.png').convert('RGBA')
    foreground = Image.open(ICON_BUILD / 'foreground.png').convert('RGBA')
    if background.size != foreground.size:
        raise ValueError('background and foreground must have the same size')
    if background.size != (BASE_SIZE, BASE_SIZE):
        raise ValueError('icon layers must be 1024x1024')

    # Flatten onto the opaque background before converting to RGB, so the
    # exported store icon has no alpha channel at all.
    opaque = Image.alpha_composite(background, foreground).convert('RGB')
    if size != BASE_SIZE:
        opaque = opaque.resize((size, size), Image.LANCZOS)
    return opaque


def main() -> None:
    STORE_ICON.mkdir(parents=True, exist_ok=True)
    for size in (BASE_SIZE, 216):
        icon = render_icon(size)
        if icon.mode != 'RGB':
            raise AssertionError('store icon must be fully opaque RGB')
        icon.save(ICON_BUILD / f'store_icon_{size}.png', optimize=True)
        icon.save(STORE_ICON / f'appgallery_icon_{size}.png', optimize=True)
        print(f'wrote {size}x{size} opaque RGB store icon')


if __name__ == '__main__':
    main()
