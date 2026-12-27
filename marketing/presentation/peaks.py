"""Limitation des crêtes entre échantillons avant le codage AAC."""
from package import *
import soundfile as sf
def process():
 for name in ['soundtrack','music']:
  f=FINAL/(name+'.wav');dest=OUT/(name+'-limite.wav')
  ff('-i',f,'-af','aresample=192000,alimiter=limit=0.735:attack=5:release=90:level=0:latency=1,aresample=48000','-c:a','pcm_s24le',dest)
  assert sf.info(dest).frames==sf.info(f).frames,(name,sf.info(dest).frames,sf.info(f).frames)
  os.replace(dest,f)
  print(name,flush=True)
if __name__=='__main__':process()
