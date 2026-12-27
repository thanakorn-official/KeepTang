"""The logo no longer has a moai, and all its files, these too, are made by
`pnpm icons keeptang` in the NOAH repository. Kept for reference.

Builds the Android 12+ splash icon (android12splash.png) from assets/Logo.png.

Android 12 and later crop the splash icon to a circle whose diameter is two
thirds of the image, so a logo that fills the image loses its edges. This
shrinks the moai until every visible pixel sits inside that circle, with a
small margin, and centres it.

The older splash (drawable/splash.png, Android 11 and below) is not cropped
and is left alone.

Run from the project root:  python tool/splash_icon.py
"""
import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
SRC = os.path.join(ROOT, 'assets', 'Logo.png')

# density: image size in px (what flutter_native_splash wrote before)
SIZES = {'mdpi': 256, 'hdpi': 384, 'xhdpi': 512, 'xxhdpi': 768, 'xxxhdpi': 1024}

# The visible circle has radius 1/3 of the image; keep the moai a little
# inside it so the circle never touches the logo.
FILL = 0.30


def fitted(size):
    logo = Image.open(SRC).convert('RGBA')
    left, top, right, bottom = logo.getbbox()
    logo = logo.crop((left, top, right, bottom))
    w, h = logo.size
    cx, cy = w / 2, h / 2
    alpha = logo.getchannel('A').load()
    # Farthest visible pixel from the centre decides the scale.
    far = max(
        math.hypot(x + 0.5 - cx, y + 0.5 - cy)
        for y in range(h)
        for x in range(w)
        if alpha[x, y] > 8
    )
    scale = FILL * size / far
    small = logo.resize(
        (max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(small, ((size - small.width) // 2, (size - small.height) // 2),
              small)
    return out


def main():
    for density, size in SIZES.items():
        image = fitted(size)
        for folder in ('drawable-%s' % density, 'drawable-night-%s' % density):
            path = os.path.join(RES, folder, 'android12splash.png')
            image.save(path, optimize=True)
            print('wrote', os.path.relpath(path, ROOT), image.size)


if __name__ == '__main__':
    main()
