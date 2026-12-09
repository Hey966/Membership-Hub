#!/usr/bin/env python3
"""Put a caption band above each rendered screen: 1080x1920 Play screenshots.

Usage: python3 tools/frame_screenshots.py <rendered dir> <output dir> <CJK font>
Captions follow docs/play-screenshots.md.
"""
import pathlib, sys
from PIL import Image, ImageDraw, ImageFont

CAPTIONS = {
    '1-home': '常用會員，一眼找到',
    '2-search': '打店名就能搜尋',
    '3-details': '一鍵打開會員頁',
    '4-wallet': '會員條碼收在本機錢包',
    '5-barcode': '結帳時直接出示',
    '6-reminders': '到期前提醒你',
    'dark-1-home': '淺色、深色都好看',
}
WIDTH, HEIGHT, BAND = 1080, 1920, 300
TOP, BOTTOM = (0x1f, 0x8a, 0x92), (0x0d, 0x4a, 0x50)


def frame(screen, caption, font):
    canvas = Image.new('RGB', (WIDTH, HEIGHT))
    draw = ImageDraw.Draw(canvas)
    for y in range(HEIGHT):  # same gradient as the icon and feature graphic
        t = y / HEIGHT
        draw.line([(0, y), (WIDTH, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    text = ImageFont.truetype(font, 76)
    box = draw.textbbox((0, 0), caption, font=text)
    draw.text(((WIDTH - (box[2] - box[0])) / 2 - box[0], (BAND - (box[3] - box[1])) / 2 - box[1]),
              caption, font=text, fill='white')
    shot = Image.open(screen).convert('RGB')
    assert shot.size == (WIDTH, HEIGHT - BAND), shot.size
    canvas.paste(shot, (0, BAND))
    return canvas


def main(source, target, font):
    source, target = pathlib.Path(source), pathlib.Path(target)
    target.mkdir(parents=True, exist_ok=True)
    for name, caption in CAPTIONS.items():
        frame(source / f'{name}.png', caption, font).save(target / f'{name}.png', optimize=True)
        print('wrote', target / f'{name}.png')


if __name__ == '__main__':
    main(*sys.argv[1:4])
