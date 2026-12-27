"""Musique et bruitages du mobile. Une version pour diffusion et une version sous la voix."""

import subprocess as sp

import numpy as np
import soundfile as sf
from sequence import BASE, LENGTH, OLD, WORK

# isort: split
from audio_mix import RATE, envelope, read, sample


def db(db_level):
    return 10 ** (db_level / 20)


def mix():
    music = read(BASE / "son/echappee.wav")
    assert len(music) == sample(LENGTH)
    effects = np.zeros_like(music)

    def cue(name, at, peak, offset=0, length=None, fade_in=0.004, fade_out=0.04):
        src = read(
            OLD
            / "final"
            / ("ambiances" if name in ("altitude", "village") else "effets")
            / (name + ".wav")
        )
        count = sample(length) if length else len(src) - sample(offset)
        clip = src[sample(offset) : sample(offset) + count].copy()
        assert len(clip) == count and sample(at) + count <= len(effects)
        envelope(clip, fade_in, True)
        envelope(clip, fade_out, False)
        effects[sample(at) : sample(at) + count] += clip * (db(peak) / abs(clip).max())

    # La moto quitte le champ après le dernier accord.
    cue("engine", 0.01, -8, 0.6, 5.75, 0.04, 1.35)
    cue("altitude", 2, -30, 3, 5.5, 0.4, 1.9)
    cue("engine", 37.26, -14, 0.45, 4.35, 0.27, 1.6)
    cue("motorcycle", 75.57, -9, 3.04, 8.16, 0.65, 1.43)
    cue("motorcycle", 104.4, -12, 4.56, 6, 0.83, 1.65)
    cue("village", 122.3, -29, 12, 8, 0.64, 2.4)
    cue("altitude", 131.88, -27, 24, 9, 0.64, 2.35)
    cue("motorcycle", 169.33, -11.5, 2.21, 10.64, 1.45, 2.52)
    cue("altitude", 172, -30, 17, 8, 1, 1.35)

    for t in (8, 24, 40, 50, 68, 80, 94, 108, 118, 132, 140, 148, 160, 172):
        cue("glisse", t - 0.165, -21)
    for t in (
        5.16,
        9.21,
        17.92,
        25.15,
        41.23,
        46.6,
        51.25,
        61.1,
        65.2,
        69.2,
        74.2,
        90.13,
        119.18,
        153.13,
        166.2,
    ):
        cue("contact", t, -22.5)
    for t in (13.5, 84.27, 86.87):
        cue("repere", t, -25)
    for t in (124, 125, 127.13, 144.06):
        cue("shutter", t - 0.17, -12, 0.52, 0.57, 0.02, 0.08)
    for t in (1.7, 39.16, 80.14, 107.4):
        n = sample(1.34)
        music[sample(t) - n : sample(t) + n] *= db(-np.hanning(2 * n).astype(np.float32) * 2.1)[
            :, None
        ]

    for target, m, e in [("diffusion", 1, 0), ("projection", -8.6, -7.2)]:
        track = music * db(m) + effects * db(e)
        envelope(track, 0.16, False)
        raw = WORK / "premix.wav"
        sf.write(raw, track, RATE, subtype="FLOAT")
        out = WORK / (target + ".part.wav")
        sp.run(
            [
                "ffmpeg",
                "-nostdin",
                "-v",
                "error",
                "-y",
                "-i",
                raw,
                "-af",
                "aresample=192000,alimiter=limit=0.56:attack=6:release=90:level=0:latency=1,aresample=48000",
                "-c:a",
                "pcm_s24le",
                out,
            ],
            check=True,
        )
        assert sf.info(out).frames == sample(LENGTH)
        out = out.replace(WORK / (target + ".wav"))
        print(target, out.stat().st_size, flush=True)


if __name__ == "__main__":
    mix()
