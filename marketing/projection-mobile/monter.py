"""Composition et assemblage des prises. Une passe de rendu par plan."""

import hashlib
import json
import subprocess as sp
import sys
import time
from pathlib import Path

import numpy as np
import skia as sk
from dessin import (
    FIRE,
    INK,
    WHITE,
    H,
    W,
    advance,
    backdrop,
    banner,
    box,
    brush,
    cinema,
    copy,
    draw,
    fast,
    image,
    sat,
    smooth,
    stamp,
    still,
    transition,
)
from PIL import Image, ImageDraw, ImageFont
from sequence import BRAND, END, FPS, PLANS, QA, ROOT, WORK, asset, inputs

FF = ["ffmpeg", "-nostdin", "-v", "error", "-y", "-threads", "1", "-filter_threads", "1"]


def probe(path):
    return json.loads(
        sp.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-select_streams",
                "v:0",
                "-show_entries",
                "stream=width,height,duration,nb_frames,avg_frame_rate",
                "-of",
                "json",
                path,
            ]
        )
    )["streams"][0]


def viewport(s, i):
    if s.kind == "wide":
        return 960, 587, 1710, 862
    if s.kind == "weather":
        return [(578, 614, 998, 774), (1478, 614, 702, 702)][i]
    if s.kind == "free":
        return [(320, 582, 410, 850), (1194, 588, 1220, 848)][i]
    if len(s.sources) == 1:
        return (511 if s.left else 1409), 540, 645, 948
    return (306 if s.left else 1124) + 491 * i, 524 + 32 * i, 438, 900


def border(w, h, phone):
    def paint(c):
        r = 32 if phone else 18
        m = 11 if phone else 7
        for i in range(6, 0, -1):
            o = i * 4 + m
            box(c, 36 - o, 46 - o, w + 2 * o, h + 2 * o, r + o, 0xFF052130, 0.058)
        box(c, 36 - m, 36 - m, w + 2 * m, h + 2 * m, r + m, 0xFF10292E)
        box(c, 36 - m + 2, 36 - m + 2, w + 2 * m - 4, h + 2 * m - 4, r + m - 2, 0xFF4C7173, 1, 1.8)
        if phone:
            box(c, 36 - m - 3, 36 + h * 0.19, 4, h * 0.09, 2, INK)
            box(c, w + 36 + m - 1, 36 + h * 0.36, 4, h * 0.13, 2, INK)

    return still(w + 72, h + 82, paint)


class View:
    proc = None

    def __init__(self, name, s, i, preview):
        path = asset(name)
        self.movie = path.suffix == ".mp4"
        if self.movie:
            info = probe(path)
            w, h = info["width"], info["height"]
        else:
            with Image.open(path) as im:
                w, h = im.size
        cx, cy, mw, mh = viewport(s, i)
        z = min(mw / w, mh / h)
        self.w, self.h = w, h = round(w * z), round(h * z)
        self.x = round(cx - w / 2)
        self.y = round(cy - h / 2)
        assert min(self.x, W - self.x - w, self.y, H - self.y - h) >= 50, (
            s,
            name,
            w,
            h,
            self.x,
            self.y,
        )
        self.phone = w < h
        self.r = sk.RRect.MakeRectXY(
            sk.Rect.MakeXYWH(0, 0, w, h), 24 if self.phone else 12, 24 if self.phone else 12
        )
        self.frame = border(w, h, self.phone)
        if self.movie:
            start = s.offset + (0 if preview is None else preview / FPS * s.speed)
            count = s.count if preview is None else 1
            assert start + (count - 1) / FPS * s.speed < float(info["duration"]), (
                path,
                start,
                count,
                info,
            )
            scale = f"scale={w}:{h}:flags=lanczos"
            vf = f"settb=AVTB,setpts=PTS/{s.speed},fps={FPS}:round=near,{scale}"
            self.proc = sp.Popen(
                FF
                + [
                    "-ss",
                    str(start),
                    "-i",
                    path,
                    "-an",
                    "-vf",
                    vf,
                    "-frames:v",
                    str(count),
                    "-threads",
                    "1",
                    "-pix_fmt",
                    "bgra",
                    "-f",
                    "rawvideo",
                    "-",
                ],
                stdout=sp.PIPE,
            )
        else:
            with Image.open(path) as im:
                shot = image(im.convert("RGB").resize((w, h), Image.Resampling.LANCZOS))
                self.pic = still(w, h, lambda c: stamp(c, shot, 0, 0, w, h), WHITE)

    def next(self):
        if not self.movie:
            return self.pic
        buf = self.proc.stdout.read(4 * self.w * self.h)
        if len(buf) != 4 * self.w * self.h:
            raise RuntimeError(self.proc.args)
        return sk.Image.fromarray(
            np.frombuffer(buf, np.uint8).reshape((self.h, self.w, 4)),
            sk.ColorType.kBGRA_8888_ColorType,
            sk.AlphaType.kOpaque_AlphaType,
        )

    def show(self, c, t, whole=False, shift=0):
        pic = self.next()
        if t < 0:
            return
        a = sat(t / 0.19) if not whole else 1
        off = 0 if whole else 35 * (1 - fast(t / 0.5))
        x = self.x + round(shift + off * (1 if self.x > 850 else -1))
        y = self.y + round(off)
        draw(c, self.frame, x - 36, y - 36, a)
        c.save()
        c.translate(x, y)
        c.clipRRect(self.r, doAntiAlias=True)
        draw(c, pic, amount=a)
        c.restore()

    def close(self):
        if self.proc:
            self.proc.stdout.close()
            if self.proc.wait() != 0:
                raise RuntimeError(self.proc.args)


def get_frame(s, j):
    return min(s.count - 1, round(j * (s.count - 1)))


# Coordonnées relatives relevées sur les prises de départ. Le pointage s’estompe
# avant l’apparition du résultat et n’agrandit jamais une zone de l’interface.
TOUCH = {
    "03-a01": (0.55, 0.33),
    "05-b02": (0.68, 0.238),
    "07-a01": (0.63, 0.31),
    "14-a015": (0.81, 0.359),
    "09-a01": (0.79, 0.685),
    "16-03-boucle": (0.58, 0.657),
    "m:book-stages": (0.586, 0.938),
    "10-a03": (0.42, 0.149),
    "10-c01": (0.54, 0.76),
    "m:fuel-route": (0.268, 0.77),
    "12-10-copie": (0.62, 0.805),
    "12-02-prep": (0.73, 0.377),
    "15-b01": (0.55, 0.274),
    "17-b01": (0.256, 0.18),
    "20-a03": (0.71, 0.27),
    "21-b03": (0.65, 0.956),
    "22-d03": (0.81, 0.215),
}


def indicator(c, view, xy, t, shift):
    if xy is None or t <= 0 or t >= 0.52:
        return
    q = sat(t / 0.52)
    x = view.x + shift + view.w * xy[0]
    y = view.y + view.h * xy[1]
    amp = min(q * 6, 1.0) * (1 - q)
    for radius, color, stroke in [(17 + 23 * q, WHITE, 9), (17 + 23 * q, FIRE, 5)]:
        b = brush(color, amp)
        b.setStyle(sk.Paint.kStroke_Style)
        b.setStrokeWidth(stroke)
        c.drawCircle(x, y, radius, b)


class Stage:
    def __init__(self, s, preview=None):
        self.s = s
        self.bg = backdrop(s)
        self.lanes = [
            [View(key, s, i, preview) for key in pair.split(">")]
            for i, pair in enumerate(s.sources)
        ]
        self.strip = s.kind in ("wide", "weather", "free")
        self.plate = None
        self.old = None

    def close(self):
        for lane in self.lanes:
            for v in lane:
                v.close()

    def frame(self, num):
        s = self.s
        t = num / FPS
        u = num / (s.count - 1)
        surf = sk.Surface(W, H)
        c = surf.getCanvas()
        draw(c, self.bg, -u * (self.bg.width() - W))
        if not self.lanes:
            cinema(c, s, t)
        else:
            if self.strip:
                banner(c, s, t)
            else:
                cue = (
                    2
                    if s.kind == "guide" and t >= 6.87
                    else 1
                    if s.kind == "guide" and t >= 4.27
                    else 0
                )
                dt = t - [0, 4.27, 6.87][cue]
                if dt > 1.3 and self.old != cue:
                    self.plate = still(W, H, lambda cv: copy(cv, s, t))
                    self.old = cue
                if self.old == cue:
                    draw(c, self.plate)
                else:
                    copy(c, s, t)
                advance(c, s, t)
            for i, lane in enumerate(self.lanes):
                if len(lane) == 2 and u >= 0.43:
                    lane[1].show(c, t, True)
                    # Le cadre reste fixe au changement de vue.
                    continue
                pair = len(self.lanes) == 2 and not self.strip
                beat = min(1.75, 0.41 * s.count / FPS) if pair else 0.43 * s.count / FPS
                delay = (beat if pair else 0.28) if i else 0
                shift = 0
                if pair and i == 0:
                    shift = 245 * (1 - smooth((t - beat + 0.2) / 0.51))
                lane[0].show(c, t - delay, self.strip and i == 0, shift)
                if i == 0:
                    key = s.sources[0].split(">")[0]
                    indicator(c, lane[0], TOUCH.get(key), t - beat + 0.72, shift)
        transition(c, s, t)
        return surf.makeImageSnapshot()


def preview(s, u=0.74):
    n = get_frame(s, u)
    st = Stage(s, n)
    try:
        im = st.frame(n)
        return Image.frombytes("RGB", (W, H), im.tobytes(), "raw", "BGRX")
    finally:
        st.close()


def sheet(ids, tag):
    w, h = 492, 277
    board = Image.new("RGB", (3 * (w + 6), ((len(ids) + 2) // 3) * (h + 28)), "#12332e")
    pen = ImageDraw.Draw(board)
    for i, k in enumerate(ids):
        s = PLANS[k]
        x = i % 3 * (w + 6)
        y = i // 3 * (h + 28)
        if all(a.is_file() for a in inputs(s)):
            im = preview(s)
            im.save(QA / f"prise-{k:02}.jpg", quality=94)
            board.paste(im.resize((w, h), Image.Resampling.LANCZOS), (x, y))
        pen.text(
            (x + 5, y + h + 2),
            f"{k:02}   /   {s.at:.1f} s   {s.label}",
            fill="#ffffff",
            font=ImageFont.truetype(str(ROOT / BRAND["font"]), 17),
        )
    board.save(QA / f"choix-{tag}.jpg", quality=93)


def clip(k):
    s = PLANS[k]
    ver = hashlib.sha256(repr(s).encode())
    ver.update(str(s.count).encode())
    for path in [
        Path(__file__),
        Path(__file__).with_name("dessin.py"),
        ROOT / "marketing/bande-annonce/design.py",
        *(ROOT / BRAND[name] for name in ("font", "wordmark", "logo")),
        *inputs(s),
    ]:
        ver.update(str(path.stat().st_mtime_ns).encode())
    return WORK / f"{k:02}-{ver.hexdigest()[:9]}.mp4"


def encode(k):
    s = PLANS[k]
    path = clip(k)
    if path.exists() and int(probe(path)["nb_frames"]) == s.count:
        return path
    tmp = path.with_suffix(".part.mp4")
    start = time.monotonic()
    stage = Stage(s)
    cmd = FF + [
        "-f",
        "rawvideo",
        "-s",
        f"{W}x{H}",
        "-pix_fmt",
        "bgra",
        "-framerate",
        str(FPS),
        "-i",
        "-",
        "-vf",
        "scale=out_color_matrix=bt709,format=yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "16",
        "-threads",
        "2",
        "-g",
        "60",
        "-bf",
        "2",
        tmp,
    ]
    proc = sp.Popen(cmd, stdin=sp.PIPE)
    try:
        for i in range(s.count):
            pic = stage.frame(i)
            proc.stdin.write(memoryview(pic))
    finally:
        proc.stdin.close()
        proc.wait()
        stage.close()
    assert proc.returncode == 0 and int(probe(tmp)["nb_frames"]) == s.count
    tmp.replace(path)
    print(k, s.at, s.kind, s.count, round(time.monotonic() - start, 1), "s", flush=True)
    return path


def assemble():
    files = [encode(k) for k in range(len(PLANS))]
    cuts = WORK / "cuts.txt"
    cuts.write_text(
        "".join(
            f"file '{path.name}'\nduration {round((s.start + s.count) * 1e6 / FPS) - round(s.start * 1e6 / FPS)}us\n"
            for s, path in zip(PLANS, files, strict=True)
        )
    )
    out = WORK / "film.mp4"
    sp.run(FF + ["-f", "concat", "-safe", "0", "-i", cuts, "-c", "copy", out], check=True)
    result = probe(out)
    assert int(result["nb_frames"]) == END and result["avg_frame_rate"] == f"{FPS}/1", result


if __name__ == "__main__":
    args = sys.argv[1:]
    if not args:
        assemble()
    elif args[0] == "preview":
        if len(args) > 1:
            sheet([int(k) for k in args[1:]], "essai")
        else:
            for a in range(0, len(PLANS), 12):
                sheet(range(a, min(a + 12, len(PLANS))), a // 12)
    else:
        for k in args:
            encode(int(k))
