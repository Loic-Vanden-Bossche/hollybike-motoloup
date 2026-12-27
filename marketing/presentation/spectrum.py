"""Recherche de bruit large bande au sein des prises originales, par seconde."""
import soundfile as sf,numpy as np
from inventory import *
def inspect():
 stats={}
 for f in sorted((OUT/'audio/raw').glob('[0-9]*.wav')):
  metrics=[]
  for a in sf.blocks(f,blocksize=48000,dtype='float32'):
   s=a.mean(axis=1)
   freqs=np.abs(np.fft.rfft(s[:32768]*np.hanning(min(s.size,32768))))+1e-10
   fmid=freqs[50:4000]
   flat=np.exp(np.log(fmid).mean())/fmid.mean()
   top=np.argmax(fmid)+50
   treble=np.sum(freqs[4000:]**2)/np.sum(freqs**2)
   metrics.append([round(float(x),4) for x in [flat,top,treble,np.std(s)]])
  stats[f.stem]=metrics
  s=np.array(metrics);print(f.stem,'flatness',np.percentile(s[:,0],[10,50,90]).round(2),'peak HF',round(s[:,2].max(),2),'noisy',np.count_nonzero((s[:,0]>.58)|(s[:,2]>.5)),flush=True)
 dump(OUT/'audio/spectrum.json',stats)
if __name__=='__main__':inspect()
