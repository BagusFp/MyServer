from PIL import Image, ImageDraw
import os

OUT = '/home/kuro/Projects/itu/ngopi-mataram/serversaku/assets/icon'
os.makedirs(OUT, exist_ok=True)
S = 2048

def draw_cat(path, scale=1.0):
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    # Cat size relative to canvas (adaptive foreground uses smaller scale)
    r = int(S * 0.34 * scale)
    orange = (240, 138, 60, 255)
    orange_dark = (201, 106, 30, 255)
    cream = (253, 247, 236, 255)
    ink = (38, 34, 31, 255)
    pink = (233, 142, 142, 255)

    # ears
    for sign in (-1, 1):
        ex = c + sign * r * 0.72
        pts = [(ex - r*0.34, c - r*0.62), (ex + r*0.34, c - r*0.62), (ex, c - r*1.28)]
        d.polygon(pts, fill=orange_dark)
        inner = [(ex - r*0.20, c - r*0.70), (ex + r*0.20, c - r*0.70), (ex, c - r*1.10)]
        d.polygon(inner, fill=pink)

    # head
    d.ellipse([c-r, c-r, c+r, c+r], fill=orange, outline=orange_dark, width=int(S*0.012*scale))

    # cheeks / muzzle
    d.ellipse([c-r*0.52, c+r*0.06, c+r*0.10, c+r*0.62], fill=cream)
    d.ellipse([c-r*0.10, c+r*0.06, c+r*0.52, c+r*0.62], fill=cream)

    # eyes
    for sign in (-1, 1):
        ex = c + sign * r * 0.38
        d.ellipse([ex-r*0.14, c-r*0.24, ex+r*0.14, c+r*0.12], fill=ink)
        d.ellipse([ex-r*0.05, c-r*0.18, ex+r*0.04, c-r*0.08], fill=(255,255,255,255))

    # nose
    d.polygon([(c-r*0.10, c+r*0.14), (c+r*0.10, c+r*0.14), (c, c+r*0.28)], fill=pink)

    # mouth
    d.arc([c-r*0.22, c+r*0.22, c, c+r*0.50], 10, 170, fill=ink, width=int(S*0.010*scale))
    d.arc([c, c+r*0.22, c+r*0.22, c+r*0.50], 10, 170, fill=ink, width=int(S*0.010*scale))

    # whiskers
    for sign in (-1, 1):
        for dy in (-0.18, 0.04, 0.24):
            x0 = c + sign * r * 0.42
            y0 = c + r * (0.20 + dy)
            x1 = c + sign * r * 1.02
            y1 = c + r * (0.10 + dy)
            d.line([x0, y0, x1, y1], fill=ink, width=int(S*0.008*scale))

    img = img.resize((1024, 1024), Image.LANCZOS)
    img.save(path)

draw_cat(f'{OUT}/cat.png', 1.0)
draw_cat(f'{OUT}/cat_foreground.png', 0.62)
print('icons written')
