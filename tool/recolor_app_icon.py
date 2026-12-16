"""Ricolora logo e icone dell'app con la palette di AppColors.

Il simbolo originale ha un gradiente verticale azzurro -> viola. Per ogni pixel
si stima la posizione nel gradiente (proiezione RGB sugli estremi) e la si
rimappa su arancio chiaro -> accento -> arancio profondo, conservando l'alpha.
Le icone legacy si ricompongono sul fondo #161622.

Uso (dalla root): python tool/recolor_app_icon.py <foreground_originale.webp>
"""
import sys
from PIL import Image

RES = 'android/app/src/main/res'
SRC_TOP, SRC_BOTTOM = (39, 207, 255), (129, 89, 255)
STOPS = [(0.0, (0xFF, 0xC4, 0x5C)), (0.5, (0xFF, 0xA6, 0x23)), (1.0, (0xE0, 0x76, 0x00))]
BACKGROUND = (0x16, 0x16, 0x22, 255)
DENSITIES = {'mdpi': (48, 108), 'hdpi': (72, 162), 'xhdpi': (96, 216),
             'xxhdpi': (144, 324), 'xxxhdpi': (192, 432)}


def target(t):
    t = min(max(t, 0.0), 1.0)
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0)
            return tuple(round(a + (b - a) * k) for a, b in zip(c0, c1))
    return STOPS[-1][1]


def recolor(image):
    image = image.convert('RGBA')
    d = [b - a for a, b in zip(SRC_TOP, SRC_BOTTOM)]
    norm = sum(x * x for x in d)
    px = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            t = sum((c - s) * k for c, s, k in zip((r, g, b), SRC_TOP, d)) / norm
            px[x, y] = (*target(t), a)
    return image


def main(source):
    fg = recolor(Image.open(source))
    fg.save('assets/images/logo.webp', lossless=True)
    for density, (legacy, size) in DENSITIES.items():
        folder = f'{RES}/mipmap-{density}'
        fg.resize((size, size), Image.LANCZOS).save(f'{folder}/ic_launcher_foreground.webp', lossless=True)
        layer = fg.resize((legacy, legacy), Image.LANCZOS)
        square = Image.new('RGBA', (legacy, legacy), BACKGROUND)
        square.alpha_composite(layer)
        square.save(f'{folder}/ic_launcher.webp', lossless=True)
        mask = Image.open(f'{folder}/ic_launcher_round.webp').convert('RGBA').getchannel('A')
        rounded = square.copy()
        rounded.putalpha(mask)
        rounded.save(f'{folder}/ic_launcher_round.webp', lossless=True)


if __name__ == '__main__':
    main(sys.argv[1])
