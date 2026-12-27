"""Fiche A4 de prise de parole pour la projection mobile de HollyBike."""

from functools import lru_cache
from io import BytesIO

import skia as sk
from dessin import FIRE, INK, SLATE, TEAL, WHITE, brush, line, signature, stamp
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from sequence import BASE, BRAND, CHAPTERS, LENGTH, ROOT

WIDTH, HEIGHT = (mm * 72 / 25.4 for mm in (210, 297))
NOTES = (
    "Imaginez qu’on prépare notre prochaine sortie ensemble. On va où ?",
    "On vote pour le Granier. Plus de place pour ma moto ? Anouk a une selle libre.",
    "Qui ouvre la route ? Qui ferme le groupe ? Et ce soir, qui partage ma chambre ?",
    "J’ai envie de rouler 80 km. Je demande une boucle, puis je choisis mes étapes.",
    "On va croiser la pluie ? Et si la route est fermée, combien de temps on perd ?",
    "Avant de quitter la vallée, je télécharge la sortie et je teste la voix dans mon casque.",
    "Regardez le premier virage. Le GPS annonce déjà celui d’après.",
    "Je retrouve les autres sur la carte. Si je tombe en panne, je peux les prévenir à l’arrêt.",
    "Aujourd’hui, j’improvise. Si je partage mon tracé, je peux masquer les abords de chez moi.",
    "Qui a avancé les frais ? On fait les comptes, puis on retrouve les photos du groupe.",
    "Vous reconnaissez les lacets du Galibier ? Regardez où les photos réapparaissent.",
    "Vous auriez dit combien de virages ? Cent dix ! Et côté garage, la vidange approche ?",
    "Voilà les cols qu’on a déjà franchis. Il nous manque quoi pour le prochain badge ?",
    "Alors, pour la prochaine sortie, quel col vous fait envie ?",
)


@lru_cache(maxsize=3)
def inter(weight):
    """Figer la graisse avant d’intégrer la police au PDF."""
    data = BytesIO()
    font = TTFont(ROOT / BRAND["font"])
    instantiateVariableFont(font, {"wght": weight, "slnt": 0}, inplace=True)
    font.save(data)
    return sk.Typeface.MakeFromData(sk.Data.MakeWithCopy(data.getvalue()))


def text(canvas, value, x, y, size, weight=450, color=SLATE):
    font = sk.Font(inter(weight), size)
    font.setLinearMetrics(True)
    font.setSubpixel(True)
    if x + font.measureText(value) > WIDTH - 28:
        raise ValueError(f"Ligne trop longue pour la fiche A4 — {value}")
    canvas.drawString(value, x, y, font, brush(color))


def clock(seconds):
    return f"{seconds // 60:02}:{seconds % 60:02}"


def draw(canvas):
    canvas.clear(WHITE)
    canvas.drawRect(sk.Rect.MakeWH(WIDTH, 116), brush(0xFFF0F9F6))
    canvas.save()
    canvas.clipRect(sk.Rect.MakeWH(WIDTH, 116))
    ring = brush(TEAL, 0.13)
    ring.setStyle(sk.Paint.kStroke_Style)
    ring.setStrokeWidth(0.65)
    for radius in range(90, 211, 7):
        canvas.drawCircle(WIDTH + 30, 176, radius, ring)
    canvas.restore()
    stamp(canvas, signature(120), 31, 18, 104, 25)
    for x in (421, 426, 431):
        line(canvas, [(x, 34), (x + 3, 26)], 2, FIRE)
    text(canvas, f"FILM MOBILE   /   {clock(LENGTH)}", 443, 34, 9.5, 750, TEAL)
    text(canvas, "Une sortie à moto", 31, 77, 29, 850, INK)
    text(
        canvas,
        "Choisissez quelques phrases à dire en direct. Laissez respirer les images.",
        32,
        99,
        11,
    )
    first, step = 139, 46.5
    line(canvas, [(81, first - 4), (81, first + step * (len(CHAPTERS) - 1) - 4)], 1, TEAL, 0.28)
    for index, ((start, title), note) in enumerate(zip(CHAPTERS, NOTES, strict=True)):
        y = first + step * index
        text(canvas, clock(start), 32, y, 11, 750, FIRE)
        canvas.drawCircle(81, y - 4, 5, brush(WHITE))
        canvas.drawCircle(81, y - 4, 3.2, brush(TEAL))
        text(canvas, title, 97, y, 12, 750, TEAL)
        text(canvas, note, 97, y + 16, 10.5, 450, INK)
    line(canvas, [(32, 782), (WIDTH - 32, 782)], 0.8, TEAL, 0.28)
    text(canvas, "APRÈS LE FILM", 32, 805, 9, 750, FIRE)
    text(
        canvas,
        "Invitez le groupe à choisir une fonction à essayer sur le téléphone.",
        118,
        805,
        10.5,
    )


def main():
    stream = sk.DynamicMemoryWStream()
    metadata = sk.PDF.Metadata()
    metadata.fTitle = "HollyBike — Une sortie à moto · Repères pour la projection"
    metadata.fAuthor = "HollyBike"
    doc = sk.PDF.MakeDocument(stream, metadata)
    draw(doc.beginPage(WIDTH, HEIGHT))
    doc.endPage()
    doc.close()
    (BASE / "Repères.pdf").write_bytes(bytes(stream.detachAsData()))


if __name__ == "__main__":
    main()
