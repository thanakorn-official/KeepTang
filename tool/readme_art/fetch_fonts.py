"""Downloads the README art fonts (Chakra Petch, Anuphan) from Google Fonts
into a local folder and writes fonts.css pointing at the files, so headless
renders never wait on the network.

Usage: python fetch_fonts.py [out_dir]   (default: fonts/ next to this file)
"""
import os
import re
import sys
import urllib.request

FAMILIES = 'family=Chakra+Petch:wght@500;600;700&family=Anuphan:wght@400;500;600'
UA = ('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0 Safari/537.36')


def get(url):
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read()


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), 'fonts')
    os.makedirs(out, exist_ok=True)
    css = get(f'https://fonts.googleapis.com/css2?{FAMILIES}&display=block').decode()
    urls = sorted(set(re.findall(r'url\((https://fonts\.gstatic\.com/[^)]+)\)', css)))
    for i, url in enumerate(urls):
        name = f'f{i:02d}.woff2'
        with open(os.path.join(out, name), 'wb') as fh:
            fh.write(get(url))
        css = css.replace(url, name)
    with open(os.path.join(out, 'fonts.css'), 'w', encoding='utf-8') as fh:
        fh.write(css)
    print(f'{len(urls)} font files')


if __name__ == '__main__':
    main()
