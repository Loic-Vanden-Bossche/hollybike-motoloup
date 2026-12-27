"""Contrôle du fichier livré, avec planches tirées du flux final décodé."""

import json
import re
import subprocess as sp
import sys
from hashlib import sha256

import numpy as np
from deliver import CHAPTERS, FF, LIGHT, MASTER
from PIL import Image, ImageDraw, ImageFont
from scenes import BRAND, END, FPS, PROOFS, ROOT, frame, scenes


def inspect(path):
    data = json.loads(
        sp.check_output(
            ["ffprobe", "-v", "error", "-of", "json", "-show_streams", "-show_chapters", path]
        )
    )
    video, audio = (
        next(s for s in data["streams"] if s["codec_type"] == kind) for kind in ("video", "audio")
    )
    assert video["codec_name"] == "h264" and video["pix_fmt"] == "yuv420p"
    assert video["avg_frame_rate"] == f"{FPS}/1"
    assert int(video["nb_frames"]) == FPS * END
    assert (video["width"], video["height"]) == ((1920, 1080) if path == MASTER else (1280, 720))
    assert (
        audio["codec_name"] == "aac"
        and int(audio["sample_rate"]) == 48000
        and audio["channels"] == 2
    )
    assert all(abs(float(s["duration"]) - END) < 0.024 for s in (video, audio))
    assert [(float(c["start_time"]), c["tags"]["title"]) for c in data["chapters"]] == CHAPTERS
    assert path != LIGHT or path.stat().st_size < 25_000_000

    # Décoder intégralement les deux pistes. Les volets colorés font partie du montage.
    decoded = sp.run(
        FF
        + [
            "-v",
            "info",
            "-nostats",
            "-xerror",
            "-i",
            path,
            "-map",
            "0:v:0",
            "-vf",
            "scale=160:90:flags=fast_bilinear,format=gray",
            "-threads:v",
            "1",
            "-fps_mode",
            "passthrough",
            "-f",
            "rawvideo",
            "-",
            "-map",
            "0:a:0",
            "-af",
            "ebur128=peak=true:framelog=verbose",
            "-f",
            "null",
            "/dev/null",
        ],
        capture_output=True,
        check=True,
    )
    pixels = np.frombuffer(decoded.stdout, dtype="uint8").reshape((END * FPS, 160 * 90))
    mean = pixels.mean(axis=1)
    flat = np.concatenate([chunk.std(axis=1) for chunk in np.array_split(pixels, 30)])
    wipe = {s["start"] for s in scenes if s["cut"] in ("mint", "dash")}
    solids = set(np.where((flat < 3) | (mean < 5) | (mean > 250))[0].tolist())
    # Le fondu au bleu nuit se termine par deux images presque uniformes.
    tail = {len(pixels) - 2, len(pixels) - 1}
    assert not solids - wipe - tail, sorted(solids - wipe - tail)
    assert mean[-1] < 30 and mean[-2] <= mean[-3] <= mean[-4]
    # Repérer un éventuel gel prolongé, même si les dimensions sont valides.
    changed = np.flatnonzero(np.any(pixels[1:] != pixels[:-1], axis=1))
    still = int(np.diff(np.r_[-1, changed, len(pixels) - 1]).max())
    assert still < FPS, still
    info = decoded.stderr.decode(errors="replace").rsplit("Summary:", 1)[-1]
    level, peak = [float(re.search(k + r":\s+([-\d.]+)", info)[1]) for k in ("I", "Peak")]
    assert peak < -1 and -17 < level < -13, (level, peak)
    with path.open("rb") as file:
        digest = sha256()
        while block := file.read(2**20):
            digest.update(block)
    checks = {
        "file": path.name,
        "bytes": path.stat().st_size,
        "sha256": digest.hexdigest(),
        "width": video["width"],
        "height": video["height"],
        "fps": FPS,
        "frames": len(pixels),
        "audioSeconds": audio["duration"],
        "LUFS": level,
        "dBTP": peak,
        "chapters": len(CHAPTERS),
        "solidFrames": sorted(solids),
        "longestIdenticalSequence": still,
    }
    (PROOFS / (path.stem + ".json")).write_text(json.dumps(checks, indent=2) + "\n")
    print(checks, flush=True)


def sheets():
    # Deux vues des plans web, plus des vérifications aux changements du guidage.
    chosen = [round(s["start"] + 0.743 * (s["end"] - s["start"] - 1)) for s in scenes]
    extra = list(
        map(frame, (19.9, 21.3, 29.8, 31.4, 48.8, 51, 56.76, 57.4, 59.72, 60.5, 65.6, 99.3))
    )
    positions = sorted(set(chosen + extra))
    expr = "+".join(f"eq(n,{x})" for x in positions)
    w, h = 544, 306
    buf = sp.check_output(
        FF
        + [
            "-xerror",
            "-i",
            MASTER,
            "-an",
            "-vf",
            f"select='{expr}',scale={w}:{h}:flags=lanczos",
            "-threads:v",
            "1",
            "-fps_mode",
            "passthrough",
            "-pix_fmt",
            "rgb24",
            "-f",
            "rawvideo",
            "-",
        ]
    )
    pictures = dict(zip(positions, np.frombuffer(buf, "uint8").reshape((len(positions), h, w, 3))))
    font = ImageFont.truetype(str(ROOT / BRAND["font"]), 18)
    for idx, batch in enumerate([chosen[k : k + 12] for k in range(0, len(chosen), 12)] + [extra]):
        page = Image.new("RGB", (3 * (w + 6), 4 * (h + 32)), "#07151a")
        draw = ImageDraw.Draw(page)
        for j, pos in enumerate(batch):
            x, y = (j % 3) * (w + 6), (j // 3) * (h + 32)
            page.paste(Image.fromarray(pictures[pos]), (x, y))
            s = next(a for a in scenes if a["start"] <= pos < a["end"])
            draw.text(
                (x + 5, y + h + 3),
                f"{pos / FPS:06.2f} s   /   " + s["label"],
                font=font,
                fill="#59e7c7",
            )
        page.save(PROOFS / f"montage-{idx}.jpg", quality=94)
    sp.run(
        FF
        + [
            "-ss",
            "5.25",
            "-i",
            MASTER,
            "-frames:v",
            "1",
            "-q:v",
            "2",
            "-update",
            "1",
            MASTER.with_suffix(".jpg"),
        ],
        check=True,
    )


if __name__ == "__main__":
    for action in sys.argv[1:] or ["full", "light", "sheets"]:
        if action == "sheets":
            sheets()
        else:
            inspect({"full": MASTER, "light": LIGHT}[action])
