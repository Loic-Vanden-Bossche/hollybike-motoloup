"""Rendu natif PDFium du document d'entretien téléchargé par Chrome."""
from pathlib import Path
import pypdfium2 as pdfium
import subprocess

root = Path(__file__).resolve().parents[3]
exports = root / 'marketing/output/presentation-client/raw/web/exports'
with pdfium.PdfDocument(exports / 'invoice.pdf') as doc:
    page = doc[0]
    bitmap = page.render(scale=1.5)
    assert bitmap.n_channels == 3 and bitmap.stride == bitmap.width*3
    subprocess.run([root/'marketing/.cache/bin/ffmpeg','-loglevel','error','-y','-threads','1',
        '-f','rawvideo','-s',f'{bitmap.width}x{bitmap.height}','-pix_fmt','bgr24','-i','-',
        '-threads','1',exports/'invoice.png'],input=bytes(bitmap.buffer),check=True)
