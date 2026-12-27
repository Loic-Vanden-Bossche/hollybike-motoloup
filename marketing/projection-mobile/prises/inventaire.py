"""Contrôler les prises et préparer les planches de sélection du montage."""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[3]
output = root / "marketing/output/projection-mobile"
mobile = output / "mobile"
font = ImageFont.truetype(
    str(root / json.loads((root / "marketing/assets/brand.json").read_text())["font"]), 14
)
shots = {
    item["file"]: item["title"]
    for name in ["index.json", "extras.json"]
    for item in json.loads((mobile / name).read_text())
}
assert set(shots) == {f.name for f in mobile.glob("*.png")}
ordered = sorted(shots)
for i in range(0, len(ordered), 36):
    sheet = Image.new("RGB", (1260, 1008), "#f2f7f5")
    pen = ImageDraw.Draw(sheet)
    for j, key in enumerate(ordered[i : i + 36]):
        x = (j % 9) * 140
        y = j // 9 * 252
        with Image.open(mobile / key) as source:
            assert source.width == 936 and 0.4 <= source.width / source.height <= 0.6
            source.thumbnail((136, 228))
            sheet.paste(source, (x, y))
        pen.text((x, y + 231), Path(key).stem, fill="#142c30", font=font)
    sheet.save(mobile / f"lot-{i // 36}.jpg", quality=90)
(mobile / "liste.txt").write_text("".join(f"{key[:-4]} · {shots[key]}\n" for key in ordered))
print(len(ordered), "écrans Android")
maps = output / "maps"
frames = json.loads((maps / "guidance.json").read_text())
assert len(frames) == 96 and all(frame["day"] for frame in frames)
for i in range(len(frames)):
    with Image.open(maps / "hud" / f"{i:03}.png") as layer:
        assert layer.mode == "RGBA"
        layer.verify()
print(len(frames), "images du guidage de jour")
