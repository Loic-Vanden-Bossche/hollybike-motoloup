"""Habillage 16/9 de la bande-annonce. Les écrans conservent leurs proportions et leur champ."""

import json
import math
from functools import lru_cache

import numpy as np
import skia as sk
from PIL import Image, ImageDraw, ImageFont
from scenes import BRAND, ROOT, photo

W, H = 1920, 1080
MINT = 0xFF59E7C7
WHITE = 0xFFF3FAF7
COPPER = 0xFFFF9855
NIGHT = 0xFF07151A
DIM = 0xFFB7D3CB
SAMPLING = sk.SamplingOptions(sk.FilterMode.kLinear)
rect = sk.Rect.MakeXYWH
PI = math.pi


def sat(t):
    return min(1.0, max(0.0, t))


def fast(t):
    return 1.0 - (1.0 - sat(t)) ** 4


def smooth(t):
    x = sat(t)
    return x * x * (3 - 2 * x)


def ink(col, a=1):
    return round(((col >> 24) & 255) * sat(a)) << 24 | (col & 0xFFFFFF)


def brush(col, a=1):
    return sk.Paint(AntiAlias=True, Color=ink(col, a))


def gradient(c, x1, y1, x2, y2, colors, loc=None):
    shader = sk.GradientShader.MakeLinear([(x1, y1), (x2, y2)], colors, loc)
    c.drawPaint(sk.Paint(Shader=shader))


def image(im):
    return sk.Image.fromarray(
        np.ascontiguousarray(im.convert("RGBA")), sk.ColorType.kRGBA_8888_ColorType
    )


@lru_cache(maxsize=9)
def bitmap(path, trim=False):
    with Image.open(path) as im:
        if trim:
            im = im.crop(im.getbbox())
        return image(im)


def stamp(c, img, x, y, w, h, alpha=1):
    if alpha <= 0:
        return
    c.drawImageRect(img, rect(x, y, w, h), SAMPLING, brush(WHITE, alpha))


def box(c, x, y, w, h, r, col, alpha=1, line=0):
    b = brush(col, alpha)
    if line:
        b.setStyle(sk.Paint.kStroke_Style)
        b.setStrokeWidth(line)
    c.drawRoundRect(rect(x, y, w, h), r, r, b)


def mark(c, x, y, w, t=1):
    h = w * 0.241
    for key, dx, ww in [("logo", 0, h * 1.08), ("wordmark", h * 1.28, w)]:
        pic = bitmap(str(ROOT / BRAND[key]), True)
        hh = pic.height() / pic.width() * ww
        stamp(c, pic, x + dx, y + (h - hh) * 0.5, ww, hh, sat(t))


def line(c, points, width, color, alpha=1):
    p = sk.Path()
    p.moveTo(*points[0])
    for xy in points[1:]:
        p.lineTo(*xy)
    b = brush(color, alpha)
    b.setStyle(sk.Paint.kStroke_Style)
    b.setStrokeWidth(width)
    b.setStrokeCap(sk.Paint.kRound_Cap)
    b.setStrokeJoin(sk.Paint.kRound_Join)
    c.drawPath(p, b)


def dot(c, x, y, r, t):
    c.drawCircle(x, y, r * (1.6 + 1.5 * (t % 1)), brush(COPPER, 0.35 * (1 - t % 1)))
    c.drawCircle(x, y, r * 1.4, brush(NIGHT))
    c.drawCircle(x, y, r, brush(COPPER))


@lru_cache(maxsize=112)
def lettering(s, size, weight, track):
    f = ImageFont.truetype(str(ROOT / BRAND["font"]), size)
    f.set_variation_by_axes([weight, 0])
    xs = []
    x = 6
    for i, letter in enumerate(s):
        xs.append(x)
        x += f.getlength(s[i : i + 2]) - f.getlength(s[i + 1 : i + 2]) + track * size
    tmp = Image.new("L", (round(x + size * 0.24 + 24), int(size * 1.55) + 16))
    pen = ImageDraw.Draw(tmp)
    for x, char in zip(xs, s):
        pen.text((x, size + 7), char, font=f, anchor="ls", fill=255)
    bounds = tmp.getbbox()
    tmp = tmp.crop(bounds)
    pix = Image.new("RGBA", tmp.size, "white")
    pix.putalpha(tmp)
    return image(pix), size + 7 - bounds[1]


def typeon(
    c,
    s,
    x,
    baseline,
    size,
    col=WHITE,
    weight=810,
    track=-0.051,
    progress=1,
    italic=False,
    align="left",
    mw=1870,
):
    if not s or progress <= 0:
        return
    img, top = lettering(s, size, weight, track)
    skew = 0.143 if italic else 0
    z = min(1.0, mw / (img.width() + img.height() * skew))
    a = fast(progress)
    c.save()
    c.translate(x, baseline)
    if align == "center":
        c.translate(-img.width() * z * 0.5, 0)
    if align == "right":
        c.translate(-img.width() * z, 0)
    c.scale(z, z)
    if skew:
        c.skew(-skew, 0)
    c.clipRect(rect(-12, -top - 6, img.width() + 24, img.height() + 11))
    paint = sk.Paint(
        AntiAlias=True,
        ColorFilter=sk.ColorFilters.Blend(ink(col, min(progress * 4, 1)), sk.BlendMode.kSrcIn),
    )
    c.drawImage(img, 0, -top + (1 - a) * (img.height() + 18), SAMPLING, paint)
    c.restore()
    return img.width() * z


def title(c, strings, x, y, size, width, t, delay=0, ital=False):
    ratio = min(
        1.0,
        min(width / (lettering(st, size, 860, -0.056)[0].width() + size * 0.15) for st in strings),
    )
    fs = round(size * ratio)
    for n, st in enumerate(strings):
        typeon(
            c,
            st,
            x,
            y + (n - (len(strings) - 1) / 2) * fs * 1.02 + fs * 0.32,
            fs,
            MINT if n == len(strings) - 1 and len(strings) > 1 else WHITE,
            860,
            -0.056,
            (t - delay - n * 0.085) / 0.45,
            italic=(ital and n == len(strings) - 1),
            mw=width,
        )
    return fs


def tag(c, x, y, label, t, col=MINT):
    a = fast(t / 0.36)
    for j in range(2):
        xx = x + j * 14
        line(c, [(xx, y), (xx + 11, y - 22)], 6, col, a)
    typeon(c, label.upper(), x + 47, y + 1, 26, col, 730, 0.115, t / 0.37)


def cover(c, k, scale=1, fx=0.5, fy=0.5):
    im = bitmap(str(photo(k)))
    z = max(W / im.width(), H / im.height()) * scale
    w, h = im.width() * z, im.height() * z
    stamp(c, im, (W - w) * fx, (H - h) * fy, w, h)


def background(c, s, u, side=None):
    # Seules les photos du club sont montées au format plein cadre.
    rev = s["reverse"] if side is None else side
    cover(c, s["photo"], 1.075 + 0.08 * u, 0.34 + 0.34 * u, 0.44)
    c.drawColor(ink(NIGHT, 0.45))
    gradient(
        c,
        0,
        0,
        W,
        0,
        (
            [0x38071318, 0x51071318, 0xDD071318, 0xFC071318]
            if rev
            else [0xFC071318, 0xDD071318, 0x51071318, 0x38071318]
        ),
        [0, 0.34, 0.66, 1],
    )
    gradient(c, 0, 0, 0, H, [0x74061318, 0x00051418, 0x80061417], [0, 0.48, 1])


def dark(c, s, u):
    cover(c, s["photo"], 1 + 0.064 * u)
    c.drawColor(0xE005141A)
    gradient(c, 0, 0, W, H, [0x44045950, 0x05051319, 0x66020D14])


def screen(c, img, cx, cy, maxw, maxh, amount=1, phone=False):
    ratio = min(maxw / img.width(), maxh / img.height())
    w = img.width() * ratio
    h = img.height() * ratio
    x = cx - w * 0.5
    y = cy - h * 0.5
    assert min(x, y, W - x - w, H - y - h) > 15, (x, y, w, h)
    r = 26 if phone else 14
    b = 11 if phone else 5
    a = sat(amount)
    for k in range(6, 0, -1):
        p = k * 5
        box(
            c,
            x - b - p,
            y - b - p + 10,
            w + 2 * b + 2 * p,
            h + 2 * b + 2 * p,
            r + b + p,
            0xFF000608,
            0.077 * a,
        )
    box(c, x - b, y - b, w + 2 * b, h + 2 * b, r + b, 0xFF02090C, a)
    box(c, x - b, y - b, w + 2 * b, h + 2 * b, r + b, 0xFF92AEA9, 0.69 * a, 1.8)
    if phone:
        box(c, x - b - 3, y + h * 0.214, 3, h * 0.071, 1.5, 0xFF75908D, 0.9 * a)
        box(c, x + w + b, y + h * 0.32, 3, h * 0.123, 1.5, 0xFF90A5A4, 0.8 * a)
    c.save()
    c.clipRRect(sk.RRect.MakeRectXY(rect(x, y, w, h), r, r), sk.ClipOp.kIntersect, True)
    stamp(c, img, x, y, w, h, a)
    c.restore()


# Points du tracé réel, dans un repère local métrique.
coords = np.array(json.loads((ROOT / "packages/app/tool/studio/data/galibier.json").read_text()))[
    ::5
]
xy = coords[:, :2] * [math.cos(math.radians(45)), -1]
xy = (xy - xy.min(axis=0)) / np.ptp(xy[:, 0])


def route(c, x, y, w, t, amp=1):
    q = sat(t)
    pts = xy * [w, w * amp] + [x, y]
    n = int((len(pts) - 1) * q) + 1
    line(c, pts, 3, WHITE, 0.19)
    line(c, pts[:n], 4.6, MINT, 0.95)
    dot(c, *pts[n - 1], 8, t * 3)


def stripe(c, t, mode):
    if not mode or t >= 0.25:
        return
    if mode == "light":
        c.drawColor(ink(0xFFFFF2DE, 0.52 * (1 - fast(t / 0.25))))
        return
    x = (W + 520) * fast(t / 0.28)
    c.save()
    c.skew(-0.28, 0)
    box(c, x, 0, W + 420, H, 0, MINT if mode == "mint" else NIGHT)
    box(c, x - 52, 0, 16, H, 0, COPPER if mode == "mint" else MINT)
    c.restore()
