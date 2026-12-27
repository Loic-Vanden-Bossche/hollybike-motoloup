"""Regrouper la copie HD et les documents à remettre, après vérification."""

import hashlib
import json
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

from livrer import LIGHT
from sequence import BASE, QA, WORK


def bundle():
    checks = json.loads((QA / (LIGHT.stem + ".json")).read_text())
    with LIGHT.open("rb") as stream:
        assert hashlib.file_digest(stream, "sha256").hexdigest() == checks["sha256"]
    files = [
        LIGHT,
        BASE / "Repères.pdf",
        BASE / "Credits.md",
        *(
            BASE / "sources" / name
            for name in ("Inter-OFL.txt", "galibier.json", "photos-club.json", "studio.json")
        ),
    ]
    tmp = WORK / "HollyBike-3min.zip"
    with ZipFile(tmp, "w") as archive:
        for path in files:
            archive.write(
                path, path.relative_to(BASE), ZIP_STORED if path == LIGHT else ZIP_DEFLATED
            )
    with ZipFile(tmp) as archive:
        assert archive.testzip() is None
    assert tmp.stat().st_size < 25_000_000
    out = tmp.replace(BASE / tmp.name)
    print(out.name, out.stat().st_size)


if __name__ == "__main__":
    bundle()
