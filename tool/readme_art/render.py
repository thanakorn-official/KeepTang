"""Builds the README art in docs/readme/ from real app screenshots.

1. Put six 1080x2400 screenshots from the app in tool/readme_art/raw/:
   dashboard, slip, add, accounts, list, categories (.png). Use Android's
   status-bar demo mode so the clock and icons are clean. Check that no
   name, email or account number is visible: these images are public.
2. python tool/readme_art/fetch_fonts.py
3. python tool/readme_art/render.py

Needs Microsoft Edge (set EDGE to its path if it is not in the usual place)
and Pillow. Edge runs with its own throwaway profile in ./edge-profile.
raw/, fonts/, out/ and edge-profile/ are not committed.
"""
import html
import os
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEST = os.path.join(REPO, 'docs', 'readme')
OUT = os.path.join(HERE, 'out')
EDGE = os.environ.get(
    'EDGE', r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe')

# (output name, screenshot in raw/, caption line 1, caption line 2)
CARDS = [
    ('1-dashboard', 'dashboard', 'ยอดเงินทุกบัญชี', 'ดูได้ในหน้าเดียว'),
    ('2-slips', 'slip', 'เลือกสลิปจากอัลบั้ม', 'แอปอ่านยอดให้'),
    ('3-add', 'add', 'จดซ้ำง่าย', 'แอปจำสิ่งที่คุณใช้บ่อย'),
    ('4-accounts', 'accounts', 'แยกยอดทุกกระเป๋า', 'ธนาคาร อีวอลเล็ต เงินสด'),
    ('5-history', 'list', 'ย้อนดูได้ทุกวัน', 'กรองและค้นหาได้'),
    ('6-categories', 'categories', 'หมวดหมู่ของคุณ', 'เลือกไอคอนและสีเอง'),
]

CARD_HTML = """<!DOCTYPE html>
<html lang="th">
<head>
<meta charset="utf-8">
<link rel="stylesheet" href="style.css">
<style>
  html, body {{ width: 540px; height: 960px; }}
  .cap {{
    position: absolute; left: 0; right: 0; top: 70px;
    text-align: center;
    font-family: 'Chakra Petch', sans-serif;
    font-weight: 600;
    font-size: 40px;
    line-height: 1.32;
    --drop: 4px;
  }}
  .cap .l2 {{ color: var(--moai-2); --drop: 3px; }}
  .phone {{ --r: 50px; --b: 11px; --cam: 14px; --cam-top: 15px;
           width: 372px; left: 84px; top: 262px; }}
</style>
</head>
<body>
  <div class="cap layer">
    <span class="cut" data-text="{l1}">{l1}</span><br>
    <span class="cut l2" data-text="{l2}">{l2}</span>
  </div>
  <div class="phone layer"><img src="raw/{shot}.png" alt=""><i class="cam"></i></div>
</body>
</html>
"""


def shoot(page, png, w, h, scale=2):
    url = 'file:///' + os.path.join(HERE, page).replace('\\', '/')
    subprocess.run([
        EDGE, '--headless=new', '--disable-gpu', '--hide-scrollbars',
        '--no-first-run', '--no-default-browser-check',
        f'--user-data-dir={os.path.join(HERE, "edge-profile")}',
        f'--force-device-scale-factor={scale}',
        f'--window-size={w},{h}',
        '--virtual-time-budget=6000',
        f'--screenshot={png}',
        url,
    ], check=True, capture_output=True, timeout=120)


def save_jpeg(png, name, size):
    im = Image.open(png).convert('RGB').resize(size, Image.LANCZOS)
    path = os.path.join(DEST, name + '.jpg')
    # subsampling=0 keeps coloured text sharp
    im.save(path, 'JPEG', quality=90, subsampling=0, optimize=True, progressive=True)
    print(f'{os.path.relpath(path, REPO)}  {os.path.getsize(path) // 1024} KB')


def save_rounded_png(png, name, radius):
    im = Image.open(png).convert('RGBA')
    big = Image.new('L', (im.width * 4, im.height * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle(
        (0, 0, big.width - 1, big.height - 1), radius=radius * 4, fill=255)
    im.putalpha(big.resize(im.size, Image.LANCZOS))
    path = os.path.join(DEST, name + '.png')
    im.save(path, optimize=True)
    print(f'{os.path.relpath(path, REPO)}  {os.path.getsize(path) // 1024} KB')


def main():
    missing = [f'raw/{shot}.png' for _, shot, _, _ in CARDS
               if not os.path.exists(os.path.join(HERE, 'raw', shot + '.png'))]
    if missing or not os.path.exists(os.path.join(HERE, 'fonts', 'fonts.css')):
        sys.exit('missing inputs: ' + ', '.join(missing or ['fonts/fonts.css']))
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(DEST, exist_ok=True)

    shoot('banner.html', os.path.join(OUT, 'banner.png'), 1280, 640)
    save_jpeg(os.path.join(OUT, 'banner.png'), 'banner', (1920, 960))

    shoot('button.html', os.path.join(OUT, 'download.png'), 400, 104)
    save_rounded_png(os.path.join(OUT, 'download.png'), 'download', 48)

    for name, shot, l1, l2 in CARDS:
        page = f'card-{name}.html'
        with open(os.path.join(HERE, page), 'w', encoding='utf-8') as fh:
            fh.write(CARD_HTML.format(shot=shot, l1=html.escape(l1), l2=html.escape(l2)))
        png = os.path.join(OUT, name + '.png')
        shoot(page, png, 540, 960)
        os.remove(os.path.join(HERE, page))
        save_jpeg(png, name, (720, 1280))


if __name__ == '__main__':
    main()
