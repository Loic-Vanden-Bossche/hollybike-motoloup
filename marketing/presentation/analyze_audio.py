"""Loudness and waveform audit. Delegates BS.1770 metering to FFmpeg."""
from inventory import *
import subprocess as sp,re
def levels(path):
 r=sp.run(['ffmpeg','-hide_banner','-nostats','-threads','1','-filter_threads','1','-i',str(path),'-vn','-af','ebur128=peak=true:framelog=verbose','-f','null','-'],capture_output=True,check=True)
 tail=r.stderr.decode(errors='replace').split('Summary:')[-1]
 return {k:float(re.search(pattern,tail)[1]) for k,pattern in {'LUFS':r'I:\s+(-?[0-9.]+) LUFS','dBTP':r'Peak:\s+(-?[0-9.]+) dBFS','LRA':r'LRA:\s+([0-9.]+) LU'}.items()}
def sources():
 import soundfile as sf
 out=OUT/'audio/analysis.json'
 stats=read(out) if out.exists() else {}
 for f in sorted((OUT/'audio/raw').glob('*.wav')):
  if f.stem.startswith('music-') or not f.exists():continue
  if f.stem in stats:continue
  info=sf.info(f)
  assert info.samplerate==48000
  stats[f.stem]=dict(seconds=round(info.duration,3),**levels(f))
  print(f.stem,stats[f.stem],flush=True);dump(out,stats)
 return stats
if __name__=='__main__':sources()
