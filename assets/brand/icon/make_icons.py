"""NAYA uygulama ikonunu, favicon'u ve Android başlatıcı ikonlarını üretir.

    python3 assets/brand/icon/make_icons.py

Tek bir tasarım her boyuta indirilir: koyu grafit zeminde Λ amblemi; açık
yüz platin, koyu yüz çelik gri, ikisi de hafif metal geçişli. Arkada çelik
mavi bir ışık. 128 pikselden büyük boyutlarda zeminde ince bir ölçü kadranı
(açılış ekranındakiyle aynı), küçüklerde yalnız amblem.

Çizim 4 kat büyük yapılıp küçültülür (kenar yumuşatma). Yalnız Pillow ve
numpy gerekir.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
APP = os.path.join(ROOT, 'apps', 'naya')
SS = 4  # süper örnekleme

BG_TOP = (27, 33, 42)
BG_BOTTOM = (7, 9, 12)
ACCENT = (141, 184, 242)
LIGHT = ((246, 248, 251), (196, 204, 214))   # açık yüz: üst, alt
DARK = ((140, 148, 158), (86, 93, 103))      # koyu yüz: üst, alt
TICK = (124, 132, 143)

# Amblem, 200×200 kutuda (assets/brand/naya-emblem-*.svg ile aynı).
TIP_L = [(100, 15), (82.3, 51), (100, 51)]
TIP_R = [(100, 15), (100, 51), (117.7, 51)]
BODY_L = [(82.3, 64), (30, 170), (66, 158), (100, 102), (100, 64)]
BODY_R = [(100, 64), (100, 102), (134, 158), (170, 170), (117.7, 64)]


def gradient(size, top, bottom, center=(0.5, 0.36), radius=0.95):
    """Ortası `top`, kenarları `bottom` olan dairesel geçiş."""
    y, x = np.mgrid[0:size, 0:size] / size
    d = np.sqrt((x - center[0]) ** 2 + (y - center[1]) ** 2) / radius
    t = np.clip(d, 0, 1)[..., None] ** 1.2
    rgb = np.array(top) * (1 - t) + np.array(bottom) * t
    return Image.fromarray(rgb.astype(np.uint8), 'RGB')


def facet(size, points, colors, box):
    """Dikey geçişli bir amblem yüzü (RGBA)."""
    x0, y0, s = box
    pts = [(x0 + px / 200 * s, y0 + py / 200 * s) for px, py in points]
    mask = Image.new('L', (size, size), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    ys = [p[1] for p in pts]
    top, bottom = min(ys), max(ys)
    col = np.zeros((size, size, 3))
    t = np.clip((np.arange(size) - top) / max(1, bottom - top), 0, 1)[:, None, None]
    col[:] = np.array(colors[0]) * (1 - t) + np.array(colors[1]) * t
    layer = Image.fromarray(col.astype(np.uint8), 'RGB').convert('RGBA')
    layer.putalpha(mask)
    return layer


def emblem(size, scale, lift=0.0):
    """Amblem katmanı; `scale` amblemin kutuya oranı."""
    s = size * scale
    x0 = (size - s) / 2
    # Görsel ağırlık merkezi aşağıda; biraz yukarı alınır.
    y0 = (size - s) / 2 - s * 0.035 - lift * s
    box = (x0, y0, s)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    for pts, cols in ((BODY_L, LIGHT), (BODY_R, DARK), (TIP_L, LIGHT), (TIP_R, DARK)):
        out = Image.alpha_composite(out, facet(size, pts, cols, box))
    return out


def glow(size, strength):
    y, x = np.mgrid[0:size, 0:size] / size
    d = np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2)
    a = np.clip(1 - d / 0.42, 0, 1) ** 2 * strength
    layer = np.zeros((size, size, 4), np.uint8)
    layer[..., :3] = ACCENT
    layer[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(layer, 'RGBA')


def dial(size, radius, alpha):
    """Açılış ekranındaki ölçü kadranı: 60 ince, 12 kalın çentik."""
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = size / 2
    for i in range(60):
        a = i / 60 * math.tau
        long = i % 5 == 0
        r0 = radius * (0.93 if long else 0.96)
        w = max(1, round(size * (0.006 if long else 0.003)))
        p0 = (c + math.sin(a) * r0, c - math.cos(a) * r0)
        p1 = (c + math.sin(a) * radius, c - math.cos(a) * radius)
        d.line([p0, p1], fill=TICK + (int(255 * alpha * (1.6 if long else 1)),), width=w)
    return layer


def tile(px, *, emblem_scale, ring=True, rounded=None, bleed=True):
    """Bir ikon karesi. `rounded` köşe yarıçapı oranı (None: kare)."""
    size = px * SS
    img = gradient(size, BG_TOP, BG_BOTTOM).convert('RGBA')
    img = Image.alpha_composite(img, glow(size, 0.22))
    if ring and px >= 128:
        img = Image.alpha_composite(img, dial(size, size * min(0.4, emblem_scale * 0.72), 0.22))
    shadow = emblem(size, emblem_scale).split()[3].filter(ImageFilter.GaussianBlur(size * 0.02))
    dark = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    dark.putalpha(shadow.point(lambda v: int(v * 0.55)))
    img = Image.alpha_composite(img, dark.transform(
        (size, size), Image.AFFINE, (1, 0, 0, 0, 1, -size * 0.012)))
    img = Image.alpha_composite(img, emblem(size, emblem_scale))
    if rounded is not None:
        mask = Image.new('L', (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=size * rounded, fill=255)
        img.putalpha(mask)
    return img.resize((px, px), Image.LANCZOS)


def foreground(px):
    """Android uyarlanabilir ikonun ön katmanı: 108dp tuvalde amblem."""
    size = px * SS
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    img = Image.alpha_composite(img, emblem(size, 0.46))
    return img.resize((px, px), Image.LANCZOS)


def background(px):
    size = px * SS
    img = gradient(size, BG_TOP, BG_BOTTOM).convert('RGBA')
    img = Image.alpha_composite(img, glow(size, 0.22))
    img = Image.alpha_composite(img, dial(size, size * 0.33, 0.18))
    return img.convert('RGB').resize((px, px), Image.LANCZOS)


def monochrome(px):
    """Android 13 temalı ikon: tek renk siluet."""
    size = px * SS
    e = emblem(size, 0.46)
    out = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    out.putalpha(e.split()[3])
    return out.resize((px, px), Image.LANCZOS)


def save(img, *path):
    full = os.path.join(*path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    img.save(full, optimize=True)
    print(os.path.relpath(full, ROOT), img.size)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    # Kaynak (mağaza, sunum).
    save(tile(1024, emblem_scale=0.56), here, 'naya-icon-1024.png')

    web = os.path.join(APP, 'web')
    # Favicon: küçükte kadran yok, köşeler yuvarlak.
    save(tile(48, emblem_scale=0.74, ring=False, rounded=0.22), web, 'favicon.png')
    save(tile(180, emblem_scale=0.6, rounded=None), web, 'icons', 'apple-touch-icon.png')
    for px in (192, 512):
        save(tile(px, emblem_scale=0.6, rounded=0.22), web, 'icons', f'Icon-{px}.png')
        # Maskeli: güvenli alan %80; amblem içeride kalır.
        save(tile(px, emblem_scale=0.46), web, 'icons', f'Icon-maskable-{px}.png')

    res = os.path.join(APP, 'android', 'app', 'src', 'main', 'res')
    for name, dp in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        folder = os.path.join(res, f'mipmap-{name}')
        legacy = round(48 * dp)
        save(tile(legacy, emblem_scale=0.58, rounded=0.22), folder, 'ic_launcher.png')
        save(tile(legacy, emblem_scale=0.58, rounded=0.5), folder, 'ic_launcher_round.png')
        layer = round(108 * dp)
        save(foreground(layer), folder, 'ic_launcher_foreground.png')
        save(background(layer), folder, 'ic_launcher_background.png')
        save(monochrome(layer), folder, 'ic_launcher_monochrome.png')
        # Açılış ekranının ortasındaki amblem (yaklaşık 96dp).
        splash = round(96 * dp) * SS
        save(emblem(splash, 0.86).resize((splash // SS, splash // SS), Image.LANCZOS),
             folder, 'launch_emblem.png')


if __name__ == '__main__':
    main()
