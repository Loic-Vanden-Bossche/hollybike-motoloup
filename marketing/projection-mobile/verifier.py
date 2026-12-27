"""Contrôle du décodage complet et planches extraites des fichiers livrés."""

import hashlib
import json
import re
import subprocess as sp
import sys

import numpy as np
from livrer import CUTS, FF, LIGHT, LIVE, MASTER
from PIL import Image, ImageDraw, ImageFont
from sequence import BRAND, CHAPTERS, END, FPS, LENGTH, PLANS, QA, ROOT, WORK


def selected_frames():
    selected = [s.start + round(0.745 * (s.count - 1)) for s in PLANS]
    # Contrôler aussi les gestes, les raccords de carte et les panneaux de guidage.
    extra = [
        5.1,
        8.95,
        14.5,
        17.92,
        21,
        25.15,
        33.96,
        40.89,
        46.25,
        55.8,
        63,
        65.34,
        81.8,
        84.8,
        87.6,
        95.3,
        100.8,
        118.85,
        141.9,
        158,
        165.92,
        178.75,
    ]
    return selected + [round(t * FPS) for t in extra]


def sheets(raw, positions):
    font = ImageFont.truetype(str(ROOT / BRAND["font"]), 18)
    w, h = 512, 288
    frames = np.memmap(raw, mode="r", dtype="uint8", shape=(len(positions), h, w, 3))
    pictures = dict(zip(positions, frames, strict=True))
    for k in range(0, len(PLANS), 12):
        batch = selected_frames()[k : min(k + 12, len(PLANS))]
        sheet(pictures, batch, k // 12, font, w, h)
    extra = selected_frames()[len(PLANS) :]
    for k in range(0, len(extra), 12):
        sheet(pictures, extra[k : k + 12], (len(PLANS) + 11 + k) // 12, font, w, h)
    sp.run(
        FF
        + [
            "-ss",
            "6.7",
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


def sheet(pictures, batch, index, font, w, h):
    page = Image.new("RGB", (3 * (w + 6), ((len(batch) + 2) // 3) * (h + 32)), "#07151a")
    draw = ImageDraw.Draw(page)
    for j, pos in enumerate(batch):
        x, y = (j % 3) * (w + 6), (j // 3) * (h + 32)
        page.paste(Image.fromarray(pictures[pos]), (x, y))
        scene = next(s for s in PLANS if s.start <= pos < s.start + s.count)
        draw.text(
            (x + 5, y + h + 3),
            f"{pos / FPS:06.2f} s   /   " + (scene.label or scene.kind),
            font=font,
            fill="#59e7c7",
        )
    page.save(QA / f"montage-{index}.jpg", quality=94)


def check(path):
    data = json.loads(
        sp.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-of",
                "json",
                "-show_streams",
                "-show_chapters",
                "-show_format",
                path,
            ]
        )
    )
    v, a = (
        next(s for s in data["streams"] if s["codec_type"] == kind) for kind in ("video", "audio")
    )
    assert v["codec_name"] == "h264" and v["pix_fmt"] == "yuv420p"
    assert v["avg_frame_rate"] == f"{FPS}/1" and int(v["nb_frames"]) == END
    assert (v["width"], v["height"]) == ((1280, 720) if path == LIGHT else (1920, 1080))
    assert a["codec_name"] == "aac" and int(a["sample_rate"]) == 48000 and a["channels"] == 2
    assert all(abs(float(s["duration"]) - LENGTH) < 0.024 for s in (v, a))
    assert [(float(c["start_time"]), c["tags"]["title"]) for c in data["chapters"]] == CHAPTERS
    assert "OpenStreetMap" in data["format"]["tags"]["comment"]
    assert path != LIGHT or path.stat().st_size < 25_000_000
    with path.open("rb") as f:
        assert b"moov" in f.read(1024)
        f.seek(0)
        sha = hashlib.file_digest(f, "sha256").hexdigest()
    cmd = FF + ["-v", "info", "-nostats", "-xerror", "-i", path]
    frames = WORK / "frames.rgb"
    if path == MASTER:
        chosen = sorted(set(selected_frames()))
        expr = "+".join(f"eq(n,{n})" for n in chosen)
        cmd += [
            "-map",
            "0:v:0",
            "-vf",
            f"select='{expr}',scale=512:288:flags=lanczos",
            "-threads:v",
            "1",
            "-fps_mode",
            "passthrough",
            "-pix_fmt",
            "rgb24",
            "-f",
            "rawvideo",
            frames,
        ]
    cmd += [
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
    ]
    decoded = sp.run(cmd, capture_output=True, check=False)
    if decoded.returncode:
        raise ValueError(decoded.stderr.decode(errors="replace")[-1500:])
    if path == MASTER:
        sheets(frames, chosen)
        frames.unlink()
    pixels = np.frombuffer(decoded.stdout, dtype="uint8").reshape(END, 160 * 90)
    flat = np.concatenate([chunk.std(axis=1) for chunk in np.array_split(pixels, 30)])
    mean = pixels.mean(axis=1)
    solids = np.flatnonzero((flat < 3) | (mean < 5) | (mean > 250)).tolist()
    changed = np.flatnonzero(np.any(pixels[1:] != pixels[:-1], axis=1))
    still = int(np.diff(np.r_[-1, changed, len(pixels) - 1]).max())
    info = decoded.stderr.decode(errors="replace").rsplit("Summary:", 1)[-1]
    level, peak = [float(re.search(k + r":\s+([-\d.]+)", info)[1]) for k in ("I", "Peak")]
    checks = {
        "file": path.name,
        "bytes": path.stat().st_size,
        "sha256": sha,
        "width": v["width"],
        "height": v["height"],
        "fps": FPS,
        "frames": len(pixels),
        "audioSeconds": a["duration"],
        "LUFS": level,
        "dBTP": peak,
        "chapters": len(CHAPTERS),
        "solidFrames": solids,
        "longestIdenticalSequence": still,
    }
    print(checks, flush=True)
    assert mean.min() > 5 and all(pos >= END - 11 for pos in solids)
    assert still < 3 * FPS and peak < -1
    assert (-27 < level < -22) if path == LIVE else (-17 < level < -13)
    (QA / (path.stem + ".json")).write_text(json.dumps(checks, indent=2) + "\n")


if __name__ == "__main__":
    for key in sys.argv[1:] or CUTS:
        check(CUTS[key])
