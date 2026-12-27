"""The logo no longer has a moai, and all its files, these too, are made by
`pnpm icons keeptang` in the NOAH repository. Kept for reference.

Builds the Android launcher icon from assets/LogoStone.png.

The icon is the moai on a black plate:
  - adaptive icon (Android 8+): a black background layer
    (@color/ic_launcher_background), so every launcher shows the same plate
    instead of some drawing their own and some none, and the moai centred
    inside the safe area of the foreground layer
  - legacy icon (Android 7): the moai on a transparent square

Run from the project root:  python tool/launcher_icon.py
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
SRC = os.path.join(ROOT, 'assets', 'LogoStone.png')
NAME = 'keeptang_receipt'

# density: (adaptive foreground px = 108dp, legacy icon px = 48dp)
DENSITIES = {
    'mdpi': (108, 48),
    'hdpi': (162, 72),
    'xhdpi': (216, 96),
    'xxhdpi': (324, 144),
    'xxxhdpi': (432, 192),
}

# The launcher shows the middle 72dp of the 108dp foreground; the moai fills
# 86% of that height, so no launcher mask cuts it.
FOREGROUND_HEIGHT = 72 / 108 * 0.86
LEGACY_HEIGHT = 0.88

ADAPTIVE_XML = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/ic_launcher_background"/>
  <foreground android:drawable="@drawable/ic_launcher_foreground"/>
  <monochrome>
      <inset
          android:drawable="@drawable/ic_launcher_monochrome"
          android:inset="18%" />
  </monochrome>
</adaptive-icon>
"""


def placed(moai, size, height_share):
    h = round(size * height_share)
    w = round(moai.width * h / moai.height)
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(moai.resize((w, h), Image.LANCZOS),
                           ((size - w) // 2, (size - h) // 2))
    return canvas


def main():
    logo = Image.open(SRC).convert('RGBA')
    moai = logo.crop(logo.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox())
    for density, (fg, legacy) in DENSITIES.items():
        placed(moai, fg, FOREGROUND_HEIGHT).save(
            os.path.join(RES, f'drawable-{density}', 'ic_launcher_foreground.png'), optimize=True)
        placed(moai, legacy, LEGACY_HEIGHT).save(
            os.path.join(RES, f'mipmap-{density}', f'{NAME}.png'), optimize=True)
    with open(os.path.join(RES, 'mipmap-anydpi-v26', f'{NAME}.xml'), 'w', encoding='utf-8') as fh:
        fh.write(ADAPTIVE_XML)
    print('launcher icon written to', os.path.relpath(RES, ROOT))


if __name__ == '__main__':
    main()
