"""Maakt de app-iconen per seizoen (Android adaptive icons + gewone/ronde iconen).

python tools/icons/make_season_icons.py  →  android/app/src/main/res/mipmap-*/ic_launcher_<thema>*.png
                                            + mipmap-anydpi-v26/ic_launcher_<thema>(_round).xml
Vertrekt van assets/icon/icon_foreground.png (het StreetForge-logo) en tekent er versiering bij.
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FG = os.path.join(ROOT, "assets", "icon", "icon_foreground.png")
S = 2  # supersampling
N = 1024 * S

def P(x, y):
    return (x * S, y * S)

def poly(d, pts, fill):
    d.polygon([P(*p) for p in pts], fill=fill)

def circle(d, c, r, fill, outline=None, width=0):
    x, y = c
    d.ellipse([P(x - r, y - r), P(x + r, y + r)], fill=fill, outline=outline, width=width * S)

def ellipse(d, c, rx, ry, fill):
    x, y = c
    d.ellipse([P(x - rx, y - ry), P(x + rx, y + ry)], fill=fill)

def line(d, a, b, w, fill):
    d.line([P(*a), P(*b)], fill=fill, width=int(w * S))
    for p in (a, b):
        circle(d, p, w / 2, fill)

def bezier(p0, p1, p2, n=24):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in [i / n for i in range(n + 1)]]

def shadow(layer, blur=10, alpha=140, off=(0, 6)):
    a = layer.split()[3].point(lambda v: v * alpha // 255)
    sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    sh.putalpha(a)
    sh = sh.filter(ImageFilter.GaussianBlur(blur * S))
    out = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    out.alpha_composite(sh, (off[0] * S, off[1] * S))
    return out

def logo():
    return Image.open(FG).convert("RGBA").resize((N, N), Image.LANCZOS)

# ------------------------------------------------------------------ achtergronden

def gradient(top, bottom):
    img = Image.new("RGBA", (N, N))
    d = ImageDraw.Draw(img)
    for y in range(N):
        t = y / (N - 1)
        d.line([(0, y), (N, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return img

def bg_christmas():
    img = gradient((18, 82, 44), (6, 34, 18))
    d = ImageDraw.Draw(img)
    rng = random.Random(3)
    for _ in range(90):
        circle(d, (rng.uniform(0, 1024), rng.uniform(0, 1024)), rng.uniform(3, 9), (255, 255, 255, rng.randint(90, 200)))
    return img

def bg_halloween():
    img = gradient((52, 18, 70), (14, 6, 22))
    d = ImageDraw.Draw(img)
    # volle maan rechtsboven
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    circle(gd, (770, 250), 150, (255, 170, 60, 110))
    glow = glow.filter(ImageFilter.GaussianBlur(40 * S))
    img.alpha_composite(glow)
    circle(d, (770, 250), 110, (255, 214, 120, 255))
    circle(d, (735, 225), 18, (240, 190, 100, 255))
    circle(d, (800, 290), 26, (240, 190, 100, 255))
    rng = random.Random(5)
    for _ in range(40):
        circle(d, (rng.uniform(0, 1024), rng.uniform(0, 600)), rng.uniform(1.5, 3.5), (255, 255, 255, rng.randint(80, 180)))
    return img

def bg_easter():
    img = gradient((70, 48, 110), (28, 22, 52))
    d = ImageDraw.Draw(img)
    rng = random.Random(9)
    cols = [(255, 184, 210), (180, 230, 255), (190, 255, 200), (255, 240, 150), (220, 195, 255)]
    for _ in range(35):
        c = rng.choice(cols)
        x, y, r = rng.uniform(0, 1024), rng.uniform(0, 1024), rng.uniform(5, 11)
        for k in range(5):
            a = k * 2 * math.pi / 5 + rng.uniform(0, 1)
            circle(d, (x + math.cos(a) * r, y + math.sin(a) * r), r * 0.7, c + (80,))
        circle(d, (x, y), r * 0.5, (255, 225, 120, 110))
    return img


def bg_toon():
    img = Image.new("RGBA", (N, N), (255, 196, 0, 255))
    d = ImageDraw.Draw(img)
    # stripboek-zonnestralen vanuit het midden
    for k in range(24):
        a0, a1 = k * 2 * math.pi / 24, (k + 0.5) * 2 * math.pi / 24
        pts = [(512, 512), (512 + math.cos(a0) * 900, 512 + math.sin(a0) * 900), (512 + math.cos(a1) * 900, 512 + math.sin(a1) * 900)]
        poly(d, pts, (255, 140, 0, 255))
    # halftone-stipjes in de hoeken
    for y in range(0, 1024, 34):
        for x in range(0, 1024, 34):
            r = max(0.0, (math.hypot(x - 512, y - 512) - 330) / 60)
            if r > 0:
                circle(d, (x + (17 if (y // 34) % 2 else 0), y), min(r, 11), (230, 60, 40, 160))
    return img

def bg_desert():
    img = gradient((30, 50, 110), (190, 95, 55))
    d = ImageDraw.Draw(img)
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    circle(ImageDraw.Draw(glow), (770, 250), 150, (255, 240, 170, 130))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(40 * S)))
    circle(d, (770, 250), 95, (255, 236, 150, 255))
    # tafelbergen en zand
    poly(d, [(0, 760), (70, 760), (100, 640), (300, 640), (330, 760), (1024, 760), (1024, 1024), (0, 1024)], (165, 72, 40, 255))
    poly(d, [(640, 760), (680, 660), (880, 660), (920, 760)], (165, 72, 40, 255))
    poly(d, [(0, 840), (1024, 820), (1024, 1024), (0, 1024)], (226, 180, 110, 255))
    return img


# ------------------------------------------------------------------ versiering op het logo

def santa_hat(d):
    red, dark = (215, 25, 35, 255), (150, 12, 22, 255)
    # schuin op de bovenkant van het tandwiel, punt flapt naar rechts
    def T(p):
        x, y = p
        return (400 + (x - 395) * 0.82, 262 + (y - 268) * 0.82)
    base_l, base_r = T((395, 268)), T((625, 222))
    outline = [T((395, 268))] + [T(q) for q in bezier((395, 268), (420, 120), (585, 112))] + \
              [T(q) for q in bezier((585, 112), (680, 110), (720, 175))] + [T((690, 190)), T((600, 168)), base_r]
    poly(d, outline, red)
    poly(d, [T(q) for q in [(560, 160), (600, 168), (690, 190), (720, 175), (700, 205), (625, 222)]], dark)
    for t in [i / 40 for i in range(41)]:
        x = base_l[0] + (base_r[0] - base_l[0]) * t
        y = base_l[1] + (base_r[1] - base_l[1]) * t
        circle(d, (x, y), 25, (250, 250, 250, 255))
    circle(d, T((728, 186)), 31, (250, 250, 250, 255))

def witch_hat(d):
    black, band = (28, 18, 36, 255), (150, 60, 210, 255)
    ellipse(d, (512, 252), 140, 28, black)
    poly(d, [(436, 247), (588, 247)] + bezier((588, 247), (560, 160), (628, 112)) + bezier((628, 112), (515, 140), (436, 247))[1:], black)
    poly(d, [(440, 241), (584, 241), (575, 214), (450, 214)], band)
    poly(d, [(498, 239), (526, 239), (526, 216), (498, 216)], (255, 205, 70, 255))
    poly(d, [(505, 233), (519, 233), (519, 222), (505, 222)], band)

def bat(d, c, s, col=(14, 6, 18, 255)):
    x, y = c
    pts = [(0, -6), (14, -20), (30, -26), (52, -18), (66, -2), (54, 2), (46, 10), (34, 4), (22, 14), (10, 6), (0, 12)]
    right = [(x + px * s, y + py * s) for px, py in pts]
    left = [(x - px * s, y + py * s) for px, py in reversed(pts)]
    poly(d, right + left, col)
    ellipse(d, (x, y), 9 * s, 13 * s, col)
    poly(d, [(x - 8 * s, y - 8 * s), (x - 4 * s, y - 22 * s), (x - 1 * s, y - 10 * s)], col)
    poly(d, [(x + 8 * s, y - 8 * s), (x + 4 * s, y - 22 * s), (x + 1 * s, y - 10 * s)], col)

def pumpkin(d, c, r):
    x, y = c
    orange, dark = (245, 120, 20, 255), (190, 80, 10, 255)
    for dx, rx in [(-0.45, 0.6), (0.45, 0.6), (-0.2, 0.62), (0.2, 0.62), (0, 0.6)]:
        ellipse(d, (x + dx * r, y), rx * r, 0.85 * r, orange if abs(dx) < 0.3 else dark)
    ellipse(d, (x, y), 0.55 * r, 0.85 * r, orange)
    poly(d, [(x - 0.08 * r, y - 0.8 * r), (x + 0.1 * r, y - 0.8 * r), (x + 0.22 * r, y - 1.15 * r), (x + 0.05 * r, y - 1.12 * r)], (70, 90, 30, 255))
    face = (255, 225, 90, 255)
    poly(d, [(x - 0.45 * r, y - 0.1 * r), (x - 0.15 * r, y - 0.1 * r), (x - 0.3 * r, y - 0.42 * r)], face)
    poly(d, [(x + 0.45 * r, y - 0.1 * r), (x + 0.15 * r, y - 0.1 * r), (x + 0.3 * r, y - 0.42 * r)], face)
    poly(d, [(x - 0.55 * r, y + 0.15 * r), (x + 0.55 * r, y + 0.15 * r), (x + 0.35 * r, y + 0.5 * r), (x + 0.15 * r, y + 0.35 * r),
             (x, y + 0.52 * r), (x - 0.15 * r, y + 0.35 * r), (x - 0.35 * r, y + 0.5 * r)], face)

def bunny_ears(d):
    white, pink = (250, 248, 245, 255), (255, 160, 190, 255)
    for cx, ang in [(440, -12), (585, 12)]:
        ear = Image.new("RGBA", (N, N), (0, 0, 0, 0))
        ed = ImageDraw.Draw(ear)
        ellipse(ed, (cx, 195), 42, 95, white)
        ellipse(ed, (cx, 203), 22, 70, pink)
        ear = ear.rotate(-ang, center=P(cx, 260), resample=Image.BICUBIC)
        d._image.alpha_composite(ear)

def egg(d, c, w, h, col, band, band2):
    x, y = c
    layer = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    pts = []
    for k in range(60):
        a = k / 60 * 2 * math.pi
        yy = math.sin(a)
        k_w = 1 - 0.18 * max(0, -yy)
        pts.append((x + math.cos(a) * w * k_w, y + yy * h))
    poly(ld, pts, col)
    mask = layer.split()[3]
    stripes = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripes)
    poly(sd, [(x - w, y - 0.12 * h), (x + w, y - 0.12 * h), (x + w, y + 0.12 * h), (x - w, y + 0.12 * h)], band)
    for k in range(5):
        cx = x - w + (k + 0.5) * 2 * w / 5
        poly(sd, [(cx - 0.12 * w, y + 0.42 * h), (cx, y + 0.28 * h), (cx + 0.12 * w, y + 0.42 * h), (cx, y + 0.56 * h)], band2)
    clipped = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    clipped.paste(stripes, (0, 0), Image.composite(stripes.split()[3], Image.new("L", (N, N), 0), mask))
    layer.alpha_composite(clipped)
    d._image.alpha_composite(shadow(layer, 6, 120, (0, 4)))
    d._image.alpha_composite(layer)

# ------------------------------------------------------------------ samenstellen

def fg_christmas():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    img.alpha_composite(logo())
    deco = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    santa_hat(d)
    img.alpha_composite(shadow(deco, 8, 120, (0, 5)))
    img.alpha_composite(deco)
    return img

def fg_halloween():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    img.alpha_composite(logo())
    deco = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    witch_hat(d)
    pumpkin(d, (735, 735), 72)
    bat(d, (745, 262), 0.95)
    bat(d, (660, 190), 0.55)
    img.alpha_composite(shadow(deco, 8, 130, (0, 5)))
    img.alpha_composite(deco)
    return img

def fg_easter():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    ears = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    bunny_ears(ImageDraw.Draw(ears))
    img.alpha_composite(shadow(ears, 8, 120, (0, 5)))
    img.alpha_composite(ears)
    img.alpha_composite(logo())
    deco = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    egg(d, (290, 740), 52, 66, (255, 184, 210, 255), (180, 230, 255, 255), (255, 240, 150, 255))
    egg(d, (748, 742), 48, 62, (190, 255, 200, 255), (220, 195, 255, 255), (255, 184, 210, 255))
    img.alpha_composite(deco)
    return img


def cactus(d, base, s, col=(46, 120, 60, 255), dark=(30, 90, 45, 255)):
    x, y = base
    def bar(x0, y0, x1, y1, w):
        line(d, (x0, y0), (x1, y1), w, col)
    bar(x, y, x, y - 150 * s, 44 * s)
    bar(x, y - 70 * s, x - 45 * s, y - 70 * s, 30 * s); bar(x - 45 * s, y - 70 * s, x - 45 * s, y - 120 * s, 30 * s)
    bar(x, y - 95 * s, x + 42 * s, y - 95 * s, 30 * s); bar(x + 42 * s, y - 95 * s, x + 42 * s, y - 135 * s, 30 * s)
    for dx in (-8, 8):
        line(d, (x + dx * s, y - 10 * s), (x + dx * s, y - 140 * s), 3 * s, dark)

def comic_star(d, c, r, fill, edge):
    pts = []
    for k in range(24):
        a = k * math.pi / 12
        rr = r if k % 2 == 0 else r * 0.62
        pts.append((c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr))
    poly(d, [(c[0] + (px - c[0]) * 1.12, c[1] + (py - c[1]) * 1.12) for px, py in pts], edge)
    poly(d, pts, fill)

def fg_toon():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    back = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    comic_star(ImageDraw.Draw(back), (512, 520), 360, (35, 60, 200, 255), (20, 20, 30, 255))
    img.alpha_composite(back)
    img.alpha_composite(logo())
    deco = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    comic_star(d, (770, 250), 52, (255, 220, 0, 255), (230, 40, 40, 255))
    comic_star(d, (250, 770), 40, (60, 200, 255, 255), (20, 20, 30, 255))
    img.alpha_composite(deco)
    return img

def fg_desert():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    img.alpha_composite(logo())
    deco = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    cactus(d, (775, 800), 1.0)
    cactus(d, (245, 805), 0.65)
    img.alpha_composite(shadow(deco, 8, 120, (0, 5)))
    img.alpha_composite(deco)
    return img

THEMES = {"christmas": (fg_christmas, bg_christmas), "halloween": (fg_halloween, bg_halloween), "easter": (fg_easter, bg_easter),
          "toon": (fg_toon, bg_toon), "desert": (fg_desert, bg_desert)}
DENS = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

def main(out_res, preview_dir=None):
    for name, (fgf, bgf) in THEMES.items():
        fg = fgf().resize((1024, 1024), Image.LANCZOS)
        bg = bgf().resize((1024, 1024), Image.LANCZOS)
        full = bg.copy()
        full.alpha_composite(fg)
        # gewoon icoon = middelste 72/108 van het adaptive icoon
        c = round(1024 * 18 / 108)
        legacy = full.crop((c, c, 1024 - c, 1024 - c))
        for dens, k in DENS.items():
            folder = os.path.join(out_res, f"mipmap-{dens}")
            os.makedirs(folder, exist_ok=True)
            lay = round(108 * k)
            fg.resize((lay, lay), Image.LANCZOS).save(os.path.join(folder, f"ic_launcher_{name}_foreground.png"))
            bg.resize((lay, lay), Image.LANCZOS).convert("RGB").save(os.path.join(folder, f"ic_launcher_{name}_background.png"))
            sz = round(48 * k)
            sq = legacy.resize((sz * 4, sz * 4), Image.LANCZOS)
            mask = Image.new("L", sq.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle([0, 0, sq.size[0] - 1, sq.size[1] - 1], radius=sq.size[0] // 6, fill=255)
            rounded = Image.new("RGBA", sq.size, (0, 0, 0, 0))
            rounded.paste(sq, (0, 0), mask)
            rounded.resize((sz, sz), Image.LANCZOS).save(os.path.join(folder, f"ic_launcher_{name}.png"))
            cm = Image.new("L", sq.size, 0)
            ImageDraw.Draw(cm).ellipse([0, 0, sq.size[0] - 1, sq.size[1] - 1], fill=255)
            rnd = Image.new("RGBA", sq.size, (0, 0, 0, 0))
            rnd.paste(sq, (0, 0), cm)
            rnd.resize((sz, sz), Image.LANCZOS).save(os.path.join(folder, f"ic_launcher_{name}_round.png"))
        any_dir = os.path.join(out_res, "mipmap-anydpi-v26")
        os.makedirs(any_dir, exist_ok=True)
        xml = ('<?xml version="1.0" encoding="utf-8"?>\n'
               '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
               f'    <background android:drawable="@mipmap/ic_launcher_{name}_background" />\n'
               f'    <foreground android:drawable="@mipmap/ic_launcher_{name}_foreground" />\n'
               '</adaptive-icon>\n')
        for suffix in ("", "_round"):
            with open(os.path.join(any_dir, f"ic_launcher_{name}{suffix}.xml"), "w", encoding="utf-8") as f:
                f.write(xml)
        if preview_dir:
            os.makedirs(preview_dir, exist_ok=True)
            m = Image.new("L", (1024, 1024), 0)
            r = round(1024 * 36 / 108)  # cirkelmasker zoals op veel Android-telefoons
            ImageDraw.Draw(m).ellipse([512 - r - 40, 512 - r - 40, 512 + r + 40, 512 + r + 40], fill=255)
            prev = Image.new("RGBA", (1024, 1024), (40, 40, 40, 255))
            prev.paste(full, (0, 0), m)
            prev.save(os.path.join(preview_dir, f"{name}.png"))

if __name__ == "__main__":
    res = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "android", "app", "src", "main", "res")
    main(res, sys.argv[2] if len(sys.argv) > 2 else None)
