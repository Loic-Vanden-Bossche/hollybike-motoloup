"""Préparer une fonction pour le champ code du MCP Chrome, onglet privé local."""

import argparse
from pathlib import Path

DRIVERS = Path(__file__).resolve().parents[2] / "presentation/maps"
# Nombre initial, total, taille du lot, horloge WebView, intervalle GPS, échelle.
SERIES = {
    "groupe": (5, 144, 12, 200, 200, 1.25),
    "guide": (6, 180, 26, 500 / 3, 500 / 3, 1.5),
    "weather": (6, 90, 8, 210, 0, 1.4),
}


def read(name):
    return (DRIVERS / f"{name}.js").read_text()


def play(action, start=None):
    if start is not None:
        first, total, batch, clock, gps, scale = SERIES[action]
        if start not in range(first, total, batch):
            raise ValueError(f"Utiliser les indices {list(range(first, total, batch))}")
        args = f'page,"{action}",{start},{min(start + batch, total)},{clock},{gps},{scale}'
        return f"async (page)=>({read('capture')})({args})"
    camera = Path(__file__).with_name("camera.js").read_text()
    helpers = {
        "capture": read("capture"),
        "still": read("still").replace("timeout:16000", "timeout:40000"),
        "loop": read("loop").replace("day:false", "day:true"),
    }
    parameters = ",".join(f"{key}:({source})" for key, source in helpers.items())
    return f'async (page)=>({camera})(page, "{action}", {{{parameters}}})'


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "action",
        choices=[
            "setup",
            "groupe",
            "solo",
            "guide",
            "weather",
            "boucle",
            "fuel",
            "roadbook",
            "radar",
            "pluie",
        ],
    )
    parser.add_argument("start", type=int, nargs="?")
    args = parser.parse_args()
    print(play(args.action, args.start))
