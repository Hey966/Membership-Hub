#!/usr/bin/env python3
"""Render the app icon and Play graphics from platform/icon/*.svg.

The PNG files are committed, so builds only copy them (tools/prepare.sh).
Run this after editing an SVG. Needs Node with Playwright (Chromium) and
Pillow:  python3 tools/render_icons.py
"""
import json, pathlib, subprocess, sys, tempfile
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICON = ROOT / 'platform/icon'
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
IOS = [  # Flutter template AppIcon.appiconset file names and pixel sizes
    ('20x20@1x', 20), ('20x20@2x', 40), ('20x20@3x', 60), ('29x29@1x', 29),
    ('29x29@2x', 58), ('29x29@3x', 87), ('40x40@1x', 40), ('40x40@2x', 80),
    ('40x40@3x', 120), ('60x60@2x', 120), ('60x60@3x', 180), ('76x76@1x', 76),
    ('76x76@2x', 152), ('83.5x83.5@2x', 167), ('1024x1024@1x', 1024)]

JS = r'''
const {chromium} = require('playwright'); const fs = require('fs');
const jobs = JSON.parse(process.argv[1]);
(async () => {
  const browser = await chromium.launch();
  for (const [svg, out, w, h] of jobs) {
    const page = await browser.newPage({viewport: {width: w, height: h}});
    const src = 'data:image/svg+xml;base64,' + fs.readFileSync(svg).toString('base64');
    await page.setContent(`<body style="margin:0"><img src="${src}" width="${w}" height="${h}" style="display:block"></body>`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({path: out, omitBackground: true});
    await page.close();
  }
  await browser.close();
})();
'''


def render(tmp):
    jobs = [[str(ICON / f'{name}.svg'), str(tmp / f'{name}.png'), w, h] for name, w, h in
            [('icon', 1024, 1024), ('foreground', 1024, 1024),
             ('monochrome', 1024, 1024), ('feature-graphic', 1024, 500)]]
    subprocess.run(['node', '-e', JS, json.dumps(jobs)], check=True)
    return {pathlib.Path(j[0]).stem: Image.open(j[1]).convert('RGBA') for j in jobs}


def scaled(image, size):
    return image.resize((size, size), Image.LANCZOS)


def opaque(image):
    return image.convert('RGB')  # App Store and Play reject alpha in some slots


def rounded(image, size):
    """Legacy (pre-Android 8) launcher icon: rounded square with a small margin."""
    from PIL import ImageDraw
    big = 1024
    mask = Image.new('L', (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle((48, 48, big - 48, big - 48), radius=200, fill=255)
    art = image.copy()
    art.putalpha(mask)
    return art.resize((size, size), Image.LANCZOS)


def main():
    with tempfile.TemporaryDirectory() as t:
        art = render(pathlib.Path(t))
    android = ICON / 'android'
    for name, factor in DENSITIES.items():
        folder = android / f'mipmap-{name}'
        folder.mkdir(parents=True, exist_ok=True)
        rounded(art['icon'], round(48 * factor)).save(folder / 'ic_launcher.png', optimize=True)
        scaled(art['foreground'], round(108 * factor)).save(folder / 'ic_launcher_foreground.png', optimize=True)
        scaled(art['monochrome'], round(108 * factor)).save(folder / 'ic_launcher_monochrome.png', optimize=True)
    ios = ICON / 'ios'
    ios.mkdir(exist_ok=True)
    for label, size in IOS:
        opaque(scaled(art['icon'], size)).save(ios / f'Icon-App-{label}.png', optimize=True)
    store = ROOT / 'docs/store-assets'
    store.mkdir(exist_ok=True)
    opaque(scaled(art['icon'], 512)).save(store / 'play-icon-512.png', optimize=True)
    opaque(art['feature-graphic']).save(store / 'play-feature-graphic-1024x500.png', optimize=True)
    print('Rendered icons into', ICON.relative_to(ROOT), 'and', store.relative_to(ROOT))


if __name__ == '__main__':
    sys.exit(main())
