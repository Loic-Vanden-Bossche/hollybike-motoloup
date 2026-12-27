"""Rendu d’un plan à la fois, depuis les prises originales en lecture seule."""

import hashlib
import json
import math
import subprocess as sp
import sys
from pathlib import Path

import numpy as np
import skia as sk
from design import (
    COPPER,
    DIM,
    MINT,
    NIGHT,
    PI,
    WHITE,
    H,
    W,
    background,
    bitmap,
    cover,
    dark,
    dot,
    fast,
    gradient,
    ink,
    line,
    mark,
    route,
    sat,
    screen,
    smooth,
    stamp,
    stripe,
    tag,
    title,
    typeon,
)
from PIL import Image, ImageDraw, ImageFont
from scenes import BASE, BRAND, END, FPS, PROOFS, ROOT, WORK, asset, photo, scenes

for folder in [BASE, WORK, PROOFS]:
    folder.mkdir(exist_ok=True, parents=True)
ff = ["ffmpeg", "-nostdin", "-v", "error", "-y", "-threads", "1", "-filter_threads", "1"]


def dims(path):
    info = sp.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=width,height,nb_frames,duration",
            "-of",
            "json",
            path,
        ]
    )
    return json.loads(info)["streams"][0]


class Take:
    def __init__(self, name, s, n, preview=False):
        self.film = name.startswith("v:")
        path = asset(name)
        if not self.film:
            self.pic = bitmap(str(path))
            return
        scale = s["speed"]
        v = dims(path)
        self.w, self.h = v["width"], v["height"]
        start = s["offset"] if not preview else s["offset"] + n / 30 * scale
        count = 1 if preview else n
        assert start + (count - 1) / 30 * scale < float(v["duration"]), (path, start, count)
        # Travailler en BGRA sans redessiner le fond ni les commandes de la carte.
        command = ff + [
            "-ss",
            str(start),
            "-i",
            str(path),
            "-an",
            "-vf",
            f"settb=AVTB,setpts=PTS/{scale},fps=30:round=near",
            "-frames:v",
            str(count),
            "-f",
            "rawvideo",
            "-pix_fmt",
            "bgra",
            "-",
        ]
        self.proc = sp.Popen(command, stdout=sp.PIPE)

    def next(self):
        if not self.film:
            return self.pic
        data = self.proc.stdout.read(self.w * self.h * 4)
        if len(data) != self.w * self.h * 4:
            raise RuntimeError(self.proc.args)
        return sk.Image.fromarray(
            np.frombuffer(data, dtype=np.uint8).reshape((self.h, self.w, 4)),
            sk.ColorType.kBGRA_8888_ColorType,
            sk.AlphaType.kOpaque_AlphaType,
        )

    def close(self):
        if self.film:
            self.proc.stdout.close()
            if self.proc.wait():
                raise RuntimeError(self.proc.args)


def entrance(c, img, x, y, w, h, t, phone=False, sign=1):
    if t < 0:
        return
    q = fast(t / 0.41)
    screen(
        c,
        img,
        x + sign * 44 * (1 - q),
        y + (1 - q) * 23,
        w * (0.956 + 0.044 * q),
        h * (0.956 + 0.044 * q),
        sat(t / 0.16),
        phone,
    )


def phone_scene(c, s, imgs, t, u):
    style = s["style"]
    r = s["reverse"]
    background(c, s, u)
    duo = len(imgs) > 1
    x = 1092 if r and duo else 824 if r else 115
    mw = 727 if duo else 1040
    if r and not duo:
        mw = 983
    if style == "movie":
        mw = 1010
    if style == "day":
        # Les plans de jour et de nuit partagent exactement le même cadre.
        screen(c, imgs[0], 1430, 540, 545, 955, 1, True)
    elif duo:
        for i, img in enumerate(imgs):
            xx = 303 + i * 471 if r else 1146 + i * 471
            yy = 540 + (-20 if i == 0 else 20)
            entrance(
                c, img, xx, yy, 438, 884, t - (0.06 if i == 0 else 0.63), True, -1 if i == 0 else 1
            )
    else:
        xx = 435 if r else 1447
        entrance(c, imgs[0], xx, 540, 670, 958, t - 0.02, True, -1 if r else 1)
    mark(c, x, 98, 195)
    tag(c, x + 3, 323, s["label"], t)
    cap = s["title"]
    if style == "guide":
        # La séquence GPS passe de la droite à la gauche, puis à un virage serré.
        if t >= 5.85:
            cap = ["Et encore", "à gauche."]
            k = t - 5.85
        elif t >= 2.86:
            cap = ["Puis", "à gauche."]
            k = t - 2.86
        else:
            k = t
        title(c, cap, x, 548, 166, mw, k, 0.03, True)
        typeon(c, "Guidage GPS", x, 828, 44, DIM, 600, -0.025, t / 0.42)
    elif style == "movie":
        title(c, cap, x, 524, 179, mw, t, 0.06, True)
        typeon(c, s["sub"], x, 802, 47, WHITE, 610, -0.03, (t - 0.52) / 0.36)
    else:
        count = s["start"] == 3030
        if count:
            v = round(110 * fast(t / 0.93))
            typeon(c, str(v), x, 588, 291, MINT, 860, -0.068, 1)
            typeon(c, "virages.", x + 4, 728, 157, WHITE, 860, -0.057, (t - 0.28) / 0.38, True)
        else:
            title(c, cap, x, 531, 168, mw, t, 0.02, True)
        if s["sub"]:
            typeon(
                c,
                s["sub"],
                x + 4,
                833 if count else 769,
                42,
                WHITE,
                560,
                -0.029,
                (t - 0.6) / 0.39,
                mw=mw,
            )
    # Une ligne courte marque l’avancée dans la séquence, hors interface.
    y = 963
    line(c, [(x, y), (x + 206, y)], 4, WHITE, 0.21)
    line(c, [(x, y), (x + 206 * u, y)], 5, COPPER)
    dot(c, x + 206 * u, y, 6, t * 1.35)


def top(c, s, t):
    tag(c, 93, 95, s["label"], t)
    typeon(c, s["title"][0], 1820, 106, 65, WHITE, 790, -0.055, t / 0.42, align="right", mw=1180)


def wide(c, s, imgs, t, u):
    dark(c, s, u)
    top(c, s, t)
    if s["style"] == "free":
        entrance(c, imgs[0], 365, 603, 400, 792, t, True, -1)
        entrance(c, imgs[1], 1203, 603, 1230, 806, t - 0.24)
    elif s["style"] == "weather":
        entrance(c, imgs[0], 676, 605, 1166, 804, t)
        entrance(c, imgs[1], 1548, 605, 536, 804, t - 0.24, True)
    elif s["style"] == "desk":
        k = int(t >= ((s["end"] - s["start"]) / 30 * 0.445))
        screen(c, imgs[k], 960, 593, 1680, 865, 1)
        if k:
            ts = t - (s["end"] - s["start"]) / 30 * 0.445
            c.drawColor(ink(MINT, 0.13 * (1 - fast(ts / 0.2))))
    else:
        screen(c, imgs[0], 960, 590, 1734, 884, 1)


def drive(c, s, imgs, t, u):
    k = s["style"]
    if k == "relief":
        stamp(c, imgs[0], 0, 0, W, H)
        gradient(c, 0, 510, 0, 1080, [0x00051418, 0xED051418])
        tag(c, 93, 791, s["label"], t)
        typeon(c, s["title"][0], 84, 965, 161, WHITE, 860, -0.055, (t - 0.08) / 0.51, True)
        typeon(c, "65,1 km", 1815, 968, 79, MINT, 730, -0.05, (t - 0.32) / 0.43, align="right")
        typeon(
            c,
            "Relief Mapzen   ·   Tracé du club",
            1814,
            1021,
            23,
            WHITE,
            530,
            -0.017,
            t / 0.3,
            align="right",
        )
    elif k == "garage":
        background(c, s, u)
        # Les deux prises sont des motos différentes du garage.
        entrance(c, imgs[0], 1096, 523, 437, 899, t, True)
        entrance(c, imgs[1], 1579, 554, 437, 899, t - 0.55, True)
        tag(c, 112, 315, "Garage", t)
        title(c, ["Chaque moto,", "son carnet."], 112, 553, 122, 717, t, 0.045, True)
        typeon(c, "Entretien et échéances", 112, 785, 44, WHITE, 540, -0.022, (t - 0.31) / 0.36)
    elif k in ("wide", "weather", "desk", "free"):
        wide(c, s, imgs, t, u)
    else:
        phone_scene(c, s, imgs, t, u)


def editorial(c, s, t, u):
    k = s["style"]
    if k in ("opening", "snap"):
        cover(c, s["photo"], 1.015 + 0.092 * u, 0.46 + 0.1 * u, 0.48)
        c.drawColor(ink(NIGHT, 0.21 if k == "opening" else 0.095))
        gradient(c, 0, 0, 0, H, [0x4100131D, 0x00091920, 0x5D031014])
        if k == "opening":
            # Traits graphiques représentant les marques d'un compte-tours.
            p = (s["start"] / 30 + t) / 3.5
            for i in range(31):
                ang = (152 + i * 7.33) * PI / 180
                x, y = math.cos(ang), math.sin(ang)
                length = 38 if i % 5 == 0 else 18
                col = MINT if i < 25 else COPPER
                line(
                    c,
                    [
                        (960 + 396 * x, 525 + 396 * y),
                        (960 + (396 + length) * x, 525 + (396 + length) * y),
                    ],
                    4.2,
                    col if i / 31 < p else WHITE,
                    1 if i / 31 < p else 0.37,
                )
            mark(c, 842, 868, 181)
        return
    if k == "launch":
        cover(c, s["photo"], 1.1 - 0.1 * u)
        c.drawColor(ink(NIGHT, 0.49))
        typeon(c, "EN SELLE.", 947, 658, 277, WHITE, 880, -0.054, (t + 0.05) / 0.33, True, "center")
        line(c, [(370, 723), (370 + 1160 * fast(t / 0.6), 723)], 9, MINT)
        return
    if k == "brand":
        cover(c, s["photo"], 1.16 - 0.105 * fast(u))
        c.drawColor(ink(NIGHT, 0.57))
        c.save()
        z = 0.83 + 0.17 * fast(t / 0.44)
        c.translate(960, 531)
        c.scale(z, z)
        mark(c, -536, -115, 815, fast(t / 0.29))
        c.restore()
        return
    if k == "question":
        cover(c, s["photo"], 1.01 + 0.095 * u)
        gradient(c, 0, 0, W, 0, [0xEF051820, 0x9407161C, 0x0409181E])
        title(c, s["title"], 110, 528, 168, 1390, t, 0.01, True)
        return
    if k == "solo":
        cover(c, s["photo"], 1.04 + 0.04 * u)
        gradient(c, 0, 0, W, 0, [0xF205131A, 0x82091B22, 0x11030E16])
        title(c, s["title"], 122, 540, 176, 1120, t, 0, True)
        return
    if k == "final":
        cover(c, s["photo"], 1.09 - 0.07 * u)
        gradient(c, 0, 0, W, 0, [0xFF06151D, 0xBA06161E, 0x3706141A])
        mark(c, 120, 190, 427, fast(t / 0.4))
        typeon(
            c, s["title"][0], 118, 596, 170, WHITE, 856, -0.056, (t - 0.14) / 0.48, True, mw=1310
        )
        typeon(c, "Sur Android et sur le web", 121, 722, 49, MINT, 626, -0.023, (t - 0.44) / 0.5)
        route(c, 1350, 892, 403, fast((t - 0.05) / 2.95), 0.83)
        c.drawColor(ink(NIGHT, smooth((u - 0.924) / 0.076)))


def picture(s, i, takes):
    duration = s["end"] - s["start"]
    u = i / (duration - 1)
    t = i / FPS
    surface = sk.Surface(W, H)
    c = surface.getCanvas()
    c.clear(NIGHT)
    if takes:
        drive(c, s, [q.next() for q in takes], t, u)
    else:
        editorial(c, s, t, u)
    stripe(c, t, s["cut"])
    return surface.makeImageSnapshot()


def preview(s, i):
    reads = [Take(n, s, i, True) for n in s["sources"]]
    out = picture(s, i, reads)
    for it in reads:
        it.close()
    return out


def clip(s):
    k = hashlib.sha256(json.dumps(s, sort_keys=True).encode())
    for f in [
        *(Path(__file__).with_name(p) for p in ["design.py", "render.py"]),
        *(ROOT / BRAND[key] for key in ["font", "wordmark", "logo"]),
        ROOT / "packages/app/tool/studio/data/galibier.json",
        *map(asset, s["sources"]),
        *([photo(s["photo"])] if s["photo"] else []),
    ]:
        k.update(str(f.stat().st_mtime_ns).encode())
    return WORK / f"{s['index']:02}-{k.hexdigest()[:10]}.mp4"


def encode(s):
    out = clip(s)
    n = s["end"] - s["start"]
    if out.exists() and int(dims(out)["nb_frames"]) == n:
        return out
    tmp = out.with_suffix(".part.mp4")
    args = ff + [
        "-f",
        "rawvideo",
        "-pix_fmt",
        "bgra",
        "-s",
        "1920x1080",
        "-framerate",
        "30",
        "-i",
        "-",
        "-vf",
        "scale=out_color_matrix=bt709,format=yuv420p",
        "-an",
        "-c:v",
        "libx264",
        "-threads",
        "2",
        "-crf",
        "15",
        "-preset",
        "veryfast",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-colorspace",
        "bt709",
        "-g",
        "60",
        "-bf",
        "2",
        str(tmp),
    ]
    proc = sp.Popen(args, stdin=sp.PIPE)
    takes = [Take(nm, s, n) for nm in s["sources"]]
    try:
        for i in range(n):
            pix = picture(s, i, takes)
            proc.stdin.write(memoryview(pix))
    finally:
        proc.stdin.close()
        proc.wait()
        for it in takes:
            it.close()
    if proc.returncode or int(dims(tmp)["nb_frames"]) != n:
        raise RuntimeError(s)
    tmp.replace(out)
    print(s["index"], s["style"], n, flush=True)
    return out


def duration_us(scene):
    # Le conteneur peut arrondir un clip à la milliseconde. Partir des deux
    # positions absolues évite de cumuler les arrondis à chaque raccord.
    return round(scene["end"] * 1_000_000 / FPS) - round(scene["start"] * 1_000_000 / FPS)


def render():
    files = [encode(s) for s in scenes]
    lst = WORK / "cuts.txt"
    lst.write_text(
        "".join(
            f"file '{f.name}'\nduration {duration_us(s)}us\n"
            for f, s in zip(files, scenes, strict=True)
        )
    )
    out = WORK / "picture.mp4"
    sp.run(ff + ["-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", out], check=True)
    assert int(dims(out)["nb_frames"]) == END * FPS


def sheets():
    for batch in range(0, len(scenes), 12):
        page = Image.new("RGB", (3 * 522, 4 * 320), (7, 20, 27))
        d = ImageDraw.Draw(page)
        for j, s in enumerate(scenes[batch : batch + 12]):
            pos = round((s["end"] - s["start"] - 1) * 0.745)
            gridx = j % 3 * 522
            gridy = j // 3 * 320
            if all(asset(i).is_file() for i in s["sources"]):
                pic = preview(s, pos)
                im = Image.frombytes("RGBA", (W, H), pic.tobytes(), "raw", "BGRA").convert("RGB")
                im.save(PROOFS / f"prise-{s['index']:02}.jpg", quality=92)
                page.paste(im.resize((516, 290), Image.Resampling.LANCZOS), (gridx, gridy))
            d.text(
                (gridx + 6, gridy + 292),
                f"{s['index']:02}   ·   {s['start'] / 30:.2f} s   /   " + s["label"],
                font=ImageFont.truetype(str(ROOT / BRAND["font"]), 18),
                fill="#64dfcd",
            )
        page.save(PROOFS / f"planche-{batch // 12}.jpg", quality=93)


if __name__ == "__main__":
    if "preview" in sys.argv:
        sheets()
    elif len(sys.argv) > 1:
        for key in sys.argv[1:]:
            encode(scenes[int(key)])
    else:
        render()
