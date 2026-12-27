"""Plans de projection. Les interfaces sont toujours rendues dans leur intégralité."""

import math
from functools import lru_cache

import skia as sk
from sequence import BRAND, FPS, ROOT, photo

# isort: split
# Le module sequence ajoute le dossier de l’habillage commun.

from design import (
    H,
    W,
    box,
    brush,
    fast,
    gradient,
    image,
    ink,
    lettering,
    line,
    sat,
    smooth,
    stamp,
    typeon,
)
from PIL import Image, ImageOps

INK = 0xFF0A242E
TEAL = 0xFF006459
FIRE = 0xFFB04214
PAPER = 0xFFF8FBF8
SKY = 0xFFC7EDE4
WHITE = 0xFFFFFFFF
ORANGE = 0xFFFF8950
SLATE = 0xFF284953


def draw(c, im, x=0, y=0, amount=1):
    if amount <= 0:
        return
    c.drawImage(
        im, round(x), round(y), sk.SamplingOptions(), None if amount >= 1 else brush(WHITE, amount)
    )


def still(w, h, paint, base=0):
    surf = sk.Surface(w, h)
    c = surf.getCanvas()
    c.clear(base)
    paint(c)
    return surf.makeImageSnapshot()


@lru_cache(maxsize=160)
def word(text, px, weight, col, gap, slant, width):
    im, top = lettering(text, px, weight, gap)
    scale = min(1.0, width / (im.width() + im.height() * (0.143 if slant else 0)))
    w = math.ceil(im.width() * scale + 12 + (0.143 * im.height() * scale if slant else 0))
    h = math.ceil(im.height() * scale + 12)
    baseline = round(top * scale) + 6

    def paint(c):
        typeon(c, text, 6, baseline, px, col, weight, gap, italic=slant, mw=width)

    return still(w, h, paint), baseline


def say(
    c, txt, x, y, size, col=INK, wt=840, *, gap=-0.052, slant=False, width=1760, align="start", q=1
):
    if not txt or q <= 0:
        return
    pic, base = word(txt, size, wt, col, gap, slant, width)
    if align == "center":
        x -= (pic.width() - 12) / 2
    if align == "end":
        x -= pic.width() - 12
    a = 1 - fast(q)
    draw(c, pic, x - 6, y - base + round(a * min(pic.height() * 0.48, 60)), sat(q * 2.7))


@lru_cache(maxsize=6)
def signature(height):
    def paint(c):
        logo = Image.open(ROOT / BRAND["logo"]).convert("RGBA")
        logo = logo.crop(logo.getbbox()).resize((height, height), Image.Resampling.LANCZOS)
        stamp(c, image(logo), 0, 0, height, height)
        fs = round(height * 0.75)
        x = height * 1.17
        for txt, col in [("Holly", INK), ("Bike", TEAL)]:
            say(c, txt, x, height * 0.768, fs, col, 900, gap=-0.065)
            x += lettering(txt, fs, 900, -0.065)[0].width() + fs * 0.045

    return still(round(height * 5.2), height + 5, paint)


def logo(c, x, y, h):
    draw(c, signature(h), x, y)


def scenery(key, w, h, fy=0.50, fx=0.50):
    with Image.open(photo(str(key))) as source:
        photo_frame = ImageOps.fit(
            source.convert("RGB"), (w, h), Image.Resampling.LANCZOS, centering=(fx, fy)
        )
    return image(photo_frame)


def backdrop(s):
    # La fenêtre s'ouvre sur le paysage et s'efface sous le texte.
    def paint(c):
        if s.kind in ("cut", "brand", "launch", "close", "end", "break"):
            fy = {265015: 0.14, 107079: 1.0, 809449: 0.65, 50916: 0.65}.get(s.bg, 0.5)
            stamp(c, scenery(s.bg, W + 88, H, fy), 0, 0, W + 88, H)
            if s.kind in ("brand", "end"):
                gradient(c, 0, 0, 0, 804, [0xEAFFFFFF, 0xABFFFFFF, 0x01FFFFFF], [0, 0.43, 1])
            if s.kind == "launch":
                gradient(c, 0, 0, 1210, 0, [0xFAFAFFF8, 0xC3FAFFF7, 0x00FFFFFF])
            if s.kind == "close":
                gradient(c, 0, 0, 0, 790, [0xFAFFF7E5, 0xAAFFF7E5, 0x00FFFFFF])
            if s.kind == "break":
                gradient(c, 0, 0, 1360, 0, [0xFAFFFFFB, 0xD9FFFFFF, 0x00FFFFFF])
            return
        gradient(c, 0, 80, 0, H, [0xFFFBFEFA, 0xFFEDF6F3])
        if s.bg:
            duo = len(s.sources) > 1
            r = 945 if duo else 879
            cx = 98 if s.left else W - 98
            cy = 492
            for k in range(13):
                b = brush(TEAL, 0.17 - 0.011 * k)
                b.setStyle(sk.Paint.kStroke_Style)
                b.setStrokeWidth(1.7)
                c.drawCircle(cx, cy, r + 18 + k * 15, b)
            c.drawCircle(cx, cy, r + 8, brush(WHITE))
            path = sk.Path()
            path.addCircle(cx, cy, r)
            c.save()
            c.clipPath(path, doAntiAlias=True)
            sw = r + 110
            stamp(c, scenery(s.bg, sw, H, 0.48), 0 if s.left else W - sw, 0, sw, H)
            gradient(c, 0, 0, 0, H, [0x19EFFCF7, 0x05003A31, 0x24003835])
            c.restore()
        else:
            for k in range(14):
                b = brush(TEAL, 0.11)
                b.setStyle(sk.Paint.kStroke_Style)
                b.setStrokeWidth(1.6)
                c.drawCircle(1970, 1030, 900 + 18 * k, b)

    return still(
        W + 88 if s.kind in ("cut", "brand", "close", "end", "break", "launch") else W,
        H,
        paint,
        PAPER,
    )


def label(c, text, x, y, t):
    q = sat(t / 0.4)
    if q <= 0:
        return
    for i in range(3):
        xx = x + 18 * i
        line(c, [(xx, y - 1), (xx + 10, y - 25)], 7, FIRE, fast((t - 0.05 * i) / 0.27))
    say(c, text.upper(), x + 69, y, 31, TEAL, 790, gap=0.062, q=q, width=628)


def copy(c, s, t):
    duo = len(s.sources) > 1
    x = (1108 if duo else 1032) if s.left else 103
    limit = 710 if duo else 800
    logo(c, x, 88, 64)
    label(c, s.label, x + 1, 315, t)
    title = s.title
    dt = t
    if s.kind == "guide":
        if t >= 6.87:
            title = "Encore|à gauche."
            dt = t - 6.87
        elif t >= 4.27:
            title = "Puis|à gauche."
            dt = t - 4.27
    lines = title.split("|")
    if s.at == 13:
        n = round(10 * fast(t / 1.35))
        say(c, str(n), x - 5, 578, 290, TEAL, 875, gap=-0.07)
        say(c, "partants !", x, 699, 132, INK, 830, q=(t - 0.29) / 0.38)
    elif s.kind == "stat":
        number = round(110 * fast(t / 1.26))
        say(c, str(number), x - 5, 573, 294, TEAL, 870, gap=-0.075)
        say(c, lines[1], x + 4, 700, 140, INK, 830, q=(t - 0.16) / 0.41)
    else:
        px = 149 if not duo else 127
        if len(lines) == 1:
            px = 132
        for phrase in lines:
            px = min(px, round(138 * limit / (lettering(phrase, 138, 855, -0.056)[0].width() + 16)))
        for j, txt in enumerate(lines):
            y = 514 + px * (j - (len(lines) - 1) / 2 + 0.32)
            say(
                c,
                txt,
                x,
                y,
                px,
                TEAL if j else INK,
                855,
                width=limit,
                q=(dt - 0.095 * j) / 0.39,
                gap=-0.056,
            )
    for i, phrase in enumerate(s.detail.split("|")):
        say(
            c,
            phrase,
            x + 3,
            812 + 62 * i if s.kind == "stat" or s.at == 13 else 771 + 61 * i,
            49,
            SLATE,
            560,
            width=limit,
            gap=-0.031,
            q=(t - 0.6 - i * 0.14) / 0.39,
        )


def advance(c, s, t):
    # Les repères typographiques restent en dehors de l’écran du téléphone.
    x = (1108 if len(s.sources) > 1 else 1032) if s.left else 103
    pct = sat(t * FPS / (s.count - 1))
    w = 255
    line(c, [(x, 952), (x + w, 952)], 5, TEAL, 0.23)
    line(c, [(x, 952), (x + w * pct, 952)], 6, TEAL)
    c.drawCircle(x + w * pct, 952, 11, brush(PAPER))
    c.drawCircle(x + w * pct, 952, 7.5, brush(FIRE))


def cinema(c, s, t):
    if s.kind == "brand":
        draw(c, signature(178), 136, 154 + 48 * (1 - fast(t / 0.5)), sat(t / 0.26))
        say(c, "Vos sorties à moto.", 143, 446, 84, TEAL, 730, q=(t - 0.3) / 0.38)
    if s.kind == "launch":
        say(c, s.title, 105, 545, 202, INK, 870, q=(t + 0.08) / 0.41)
        line(c, [(109, 610), (109 + 545 * fast(t / 0.65), 610)], 12, FIRE)
    if s.kind == "break":
        first, second = s.title.split("|")
        say(c, first, 98, 480, 124, INK, q=t / 0.42)
        say(c, second, 98, 646, 167, TEAL, 880, q=(t - 0.12) / 0.5)
    if s.kind == "close":
        say(c, s.title, 960, 325, 145, INK, 840, align="center", q=t / 0.58)
    if s.kind == "end":
        draw(c, signature(149), 114, 146, sat(t / 0.28))
        say(c, s.title, 116, 430, 108, TEAL, q=(t - 0.14) / 0.45)
        say(c, "Sur Android", 119, 533, 48, INK, 630, gap=-0.02, q=(t - 0.36) / 0.39)
        if t > 3.64:
            c.drawColor(ink(PAPER, smooth((t - 3.64) / 0.36)))


def banner(c, s, t):
    logo(c, 95, 48, 56)
    say(c, s.label, 440, 92, 42, TEAL, 740, width=575, gap=-0.036, q=t / 0.3)
    say(c, s.title, 1820, 97, 62, INK, 820, width=884, align="end", q=(t - 0.04) / 0.39)

    if s.kind == "weather":
        say(
            c, "Prévisions au passage", 578, 210, 41, TEAL, 730, align="center", q=(t - 0.08) / 0.32
        )
        say(c, "Radar de pluie", 1478, 210, 41, TEAL, 730, align="center", q=(t - 0.08) / 0.32)
        say(
            c,
            "RainViewer · OpenFreeMap · © OpenMapTiles",
            1478,
            967,
            24,
            SLATE,
            560,
            align="center",
            gap=-0.01,
            q=(t - 0.32) / 0.3,
        )
        say(
            c,
            "© OpenStreetMap · Mapzen",
            1478,
            999,
            24,
            SLATE,
            560,
            align="center",
            gap=-0.01,
            q=(t - 0.32) / 0.3,
        )


def transition(c, s, t):
    if s.at not in (8, 24, 40, 50, 68, 80, 94, 108, 118, 132, 140, 148, 160, 172) or t > 0.26:
        return
    x = smooth(t / 0.26) * 2500
    c.save()
    c.skew(-0.19, 0)
    box(c, x - 355, 0, 330, H, 0, SKY)
    box(c, x - 35, 0, 75, H, 0, TEAL)
    box(c, x + 40, 0, 14, H, 0, ORANGE)
    c.restore()
