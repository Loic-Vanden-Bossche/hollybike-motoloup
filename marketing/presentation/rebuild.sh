#!/usr/bin/env bash
# Reconstruction depuis les prises et fichiers son déjà sauvegardés.
set -euo pipefail
cd "$(dirname "$0")/../.."
P=marketing/presentation
O=marketing/output/presentation-client
export PATH="$PWD/marketing/.cache/bin:$PWD/marketing/.cache/studio/bin:$PATH"
export OPENBLAS_NUM_THREADS=1
for tool in ffmpeg ffprobe python; do command -v "$tool" >/dev/null; done
test -d "$O/raw/mobile" && test -s "$O/audio/raw/01-ouverture.wav" || { echo "Les prises et la musique doivent être restaurées pour ce montage." >&2; exit 1; }
exec 9>"$O/.render.lock"
flock -n 9 || { echo 'Un autre rendu est actif.' >&2; exit 1; }
python -c 'import numpy,scipy, PIL,soundfile,shutil;assert shutil.disk_usage(".").free > 16*1024**3, "Prévoir 16 Gio libres"'
mkdir -p "$O/previews"
python "$P/mobile/check.py"
python "$P/web/check.py"
python "$P/web/check.py" --complement
if [ "$#" -gt 0 ]; then
  python "$P/movie.py" "$@"
  exit
fi
if [ ! -s "$O/inventory/feature-inventory.json" ]; then python "$P/inventory.py"; fi
python -u "$P/movie.py" concat
python -u "$P/mix.py"
python -u "$P/peaks.py"
python -u "$P/package.py"
python -u "$P/quality.py"
python -u "$P/quality.py" colour
python -u "$P/quality.py" audio
python -u "$P/report.py"
python -u "$P/verify.py"
