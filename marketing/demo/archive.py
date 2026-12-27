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
    edition = "cartes" if model.get("previewFormat") == "map-v3" else "photos"
    target = folder.parent / f"HollyBike-{model['prefix']}-{edition}.zip"
    src = Path(__file__).parent
    with ZipFile(target, "x", ZIP_DEFLATED, compresslevel=6) as result:
        for name in ("index.html", "photos.html", "credits.json", "agenda.json", "campaign.json"):
            result.write(folder / name, name)
        for table, row, tag in model["rows"]:
            if table in ("club_place_posts", "rider_bikes") and row["photo"]:
                key = tag if table == "rider_bikes" else row["place"]["$ref"]
                result.write(folder / "collection" / (key + ".jpg"), "collection/" + key + ".jpg")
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
