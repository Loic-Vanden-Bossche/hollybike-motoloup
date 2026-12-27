"""Conformer les captures des WebViews et réunir les contrôles Flutter des mêmes points GPS."""

import json
import subprocess as sp
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[3] / "marketing/output/projection-mobile/maps"
RATES = {
    "groupe": (144, 15),
    "guide": (180, 15),
    "weather": (90, 15),
    "radar": (13, 1.5),
}


def render(stem):
    total, fps = RATES[stem]
    if stem != "radar":
        shots = sorted(
            (item for log in OUT.glob(f"{stem}-*.json") for item in json.loads(log.read_text())),
            key=lambda a: a["i"],
        )
        assert len(shots) == total
        assert all(i == item["i"] and not item["forbidden"] for i, item in enumerate(shots))
        if stem == "guide":
            assert all(item["ready"] and not item["failed"] for item in shots)
        if stem == "groupe":
            assert all(item["valid"] and item["people"] == 5 for item in shots)
        print(
            stem,
            "Tuiles complémentaires en chargement",
            [s["i"] for s in shots if not s["loaded"]][:14],
        )
    assert all((OUT / stem / f"{i:04d}.jpg").stat().st_size > 10000 for i in range(total))
    ff = [
        "ffmpeg",
        "-y",
        "-loglevel",
        "error",
        "-filter_threads",
        "1",
        "-filter_complex_threads",
        "1",
        "-threads",
        "1",
        "-framerate",
        str(fps),
        "-i",
        OUT / stem / "%04d.jpg",
    ]
    if stem == "guide":
        ff += [
            "-threads",
            "1",
            "-framerate",
            "5",
            "-i",
            OUT / "hud/%03d.png",
            "-filter_complex",
            "[0:v]scale=828:1596:flags=lanczos[base];[base][1:v]overlay=0:0:format=auto,fps=30,format=yuv420p",
        ]
    else:
        ff += ["-vf", "crop=trunc(iw/2)*2:trunc(ih/2)*2,fps=30,format=yuv420p"]
    out = OUT / (stem + ".mp4")
    sp.run(
        ff
        + [
            "-frames:v",
            str(round(30 * total / fps)),
            "-an",
            "-c:v",
            "libx264",
            "-threads",
            "1",
            "-preset",
            "veryfast",
            "-crf",
            "15",
            "-movflags",
            "+faststart",
            out,
        ],
        check=True,
    )
    data = json.loads(
        sp.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "stream=nb_frames,duration,width,height",
                "-of",
                "json",
                out,
            ]
        )
    )["streams"][0]
    assert int(data["nb_frames"]) == round(30 * total / fps)
    print(out.name, data)


if __name__ == "__main__":
    for name in sys.argv[1:] or RATES:
        render(name)
