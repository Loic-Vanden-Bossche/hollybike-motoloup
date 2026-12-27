# Charger depuis le dépôt HollyBike.
export PATH="$PWD/marketing/.cache/studio/bin:$PWD/marketing/.cache/bin:$PATH"
export PYTHONPATH="$PWD/marketing/.cache/trailerlib"
export LD_LIBRARY_PATH="$PYTHONPATH/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export OPENBLAS_NUM_THREADS=1
T=marketing/bande-annonce
B=marketing/output/bande-annonce
