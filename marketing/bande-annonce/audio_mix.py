"""Mixage stéréo à l'image. Le montage n'utilise aucun son des vidéos sources."""

import subprocess as sp

import numpy as np
import soundfile as sf
from scenes import BASE, END, RAW, WORK

RATE = 48000
SOUNDS = RAW.parent / "final"
WORK.mkdir(parents=True, exist_ok=True)


def sample(t):
    return round(RATE * t)


def read(path):
    wav, rate = sf.read(path, dtype="float32", always_2d=True)
    assert rate == RATE and wav.shape[1] == 2, path
    return wav


def envelope(track, length, rising):
    count = sample(length)
    if count > 0:
        ramp = np.sin(np.linspace(0, np.pi / 2, count, dtype=np.float32)) ** 2
        if rising:
            track[:count] *= ramp[:, None]
        else:
            track[-count:] *= ramp[::-1, None]


def mix():
    master = read(BASE / "son/sommets.wav")
    assert len(master) == sample(END)
    # Laisser de la place au moteur dans le silence avant le survol.
    for t, depth, width in [(3.5, 1.4, 0.75), (36.2, 2.8, 1.48), (76.4, 1.5, 0.76)]:
        n = sample(width)
        dab = np.hanning(2 * n).astype(np.float32)
        master[sample(t) - n : sample(t) + n] *= (10 ** (-depth / 20 * dab))[:, None]

    def lay(name, at, peak, offset=0, duration=None, fade_in=0.003, fade_out=0.03):
        fx = read(SOUNDS / ("ambiances" if name == "altitude" else "effets") / (name + ".wav"))
        count = sample(duration) if duration else len(fx) - sample(offset)
        cue = fx[sample(offset) : sample(offset) + count]
        assert len(cue) == count and sample(at) + count <= len(master)
        envelope(cue, fade_in, True)
        envelope(cue, fade_out, False)
        master[sample(at) : sample(at) + count] += cue * (10 ** (peak / 20) / np.max(np.abs(cue)))

    lay("engine", 0.035, -7, 0.39, 5.96, 0.08, 1.2)
    lay("motorcycle", 31.12, -9, 2.46, 9.84, 1.1, 1.3)
    lay("altitude", 35.55, -25, 0, 5.6, 0.54, 1.2)
    lay("motorcycle", 73.38, -14, 4.65, 6.1, 1.43, 1.55)
    lay("altitude", 75.7, -27, 21, 12, 1, 3.4)
    for t in (8, 19, 29, 48, 64.5, 96, 107):
        lay("glisse", t - 0.23, -21)
    for t in (12.65, 50, 56.9, 59.9, 73.67):
        lay("contact", t, -21)
    lay("validation", 13.02, -24)
    for t in (81.5, 82.5, 99):
        lay("shutter", t - 0.17, -14 if t < 90 else -11, 0.52, 0.57, 0.025, 0.09)
    lay("altitude", 111.84, -33, 4.5, 4.16, 1.1, 1.83)
    envelope(master, 0.09, False)
    premix = WORK / "premix.wav"
    sf.write(premix, master, RATE, subtype="FLOAT")
    # Suréchantillonnage et marge pour les crêtes après compression AAC.
    out = WORK / "mix.wav"
    sp.run(
        [
            "ffmpeg",
            "-nostdin",
            "-v",
            "error",
            "-y",
            "-i",
            premix,
            "-af",
            "volume=0.7dB,aresample=192000,alimiter=limit=0.74:attack=5:release=90:level=0:latency=1,aresample=48000",
            "-c:a",
            "pcm_s24le",
            out,
        ],
        check=True,
    )
    assert sf.info(out).frames == sample(END)


if __name__ == "__main__":
    mix()
