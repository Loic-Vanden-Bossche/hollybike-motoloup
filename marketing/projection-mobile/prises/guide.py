"""Prises transparentes du guidage de jour dans le dossier du film court."""

import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

from clair import app, film, relocate, root

with TemporaryDirectory(dir=film, prefix="projection_guide_") as folder:
    target = Path(folder)
    driver = target / "guide.dart"
    code = (
        relocate(film / "guide.dart", target)
        .replace("HollyTheme.dark", "HollyTheme.light")
        .replace("day: false", "day: true")
        .replace("presentation-client/raw/maps", "projection-mobile/maps")
    )
    assert "projection-mobile/maps" in code and "presentation-client" not in code
    driver.write_text(code)
    subprocess.run(
        [
            "flock",
            str(root / "marketing/.cache/app.lock"),
            "nice",
            "flutter",
            "test",
            "--no-pub",
            "--concurrency=1",
            "-r",
            "expanded",
            str(driver.relative_to(app)),
        ],
        cwd=app,
        check=True,
    )
