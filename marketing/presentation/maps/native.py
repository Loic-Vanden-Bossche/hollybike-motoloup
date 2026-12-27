"""Combine the two actual GuidePanel layers for a matching fix."""
from encode import *
for base in sorted(out.glob('extra-*.jpg')):
    cue=base.stem.removeprefix('extra-')
    name={'explore':'depart','recenter':'depart','radar':'travaux'}.get(cue,cue)
    hud=out/'hud-extra'/(name+'.png')
    dest=out/('gps-'+cue+'.jpg')
    if dest.exists() and dest.stat().st_mtime>max(base.stat().st_mtime,hud.stat().st_mtime):continue
    print(cue,flush=True)
    subprocess.run([exe('ffmpeg'),'-v','error','-y','-threads','1','-i',base,'-i',hud,'-filter_complex','[0:v]scale=828:1596:flags=lanczos[base];[base][1:v]overlay=0:0:format=auto','-frames:v','1','-q:v','1',dest],check=True)
