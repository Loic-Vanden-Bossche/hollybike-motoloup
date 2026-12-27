"""Pack only campaign data, gallery and credits. Never include a target-specific plan."""

import argparse
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

if __package__:
    from . import guide, install
else:
    import guide
    import install


def archive(folder: Path) -> Path:
    model, _ = install.load(folder)
    # Verify the media and reference map independently of any real target.
    state = dict(club=1, owner=1, next={t: 2 for t in install.PK})
    install.prepare(folder, state)
    guide.generate(folder)
    target = folder.parent / f"HollyBike-{model['prefix']}.zip"
    src = Path(__file__).parent
    with ZipFile(target, "x", ZIP_DEFLATED, compresslevel=6) as result:
        for name in ("index.html", "agenda.json", "campaign.json"):
            result.write(folder / name, name)
        for key in sorted(model["files"]):
            result.write(folder / "media" / key, "media/" + key)
        for doc in ("README.md", "visuels.md", "data/README.md"):
            result.write(src / doc, doc)
    with ZipFile(target) as result:
        install.require(result.testzip() is None, "Archive endommagée")
    return target


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("folder", type=Path)
    print(archive(cli.parse_args().folder))
