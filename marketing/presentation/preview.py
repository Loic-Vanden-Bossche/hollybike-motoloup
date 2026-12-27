"""Galerie locale, prise en charge des requêtes partielles du lecteur."""
import http.server, re, threading
from inventory import FINAL
class Local(http.server.SimpleHTTPRequestHandler):
 def __init__(self,*args,**kw):
  super().__init__(*args,directory=str(FINAL),**kw)
 def log_message(self,*a):pass
 def do_POST(self):
  if self.path!='/close' or 'Origin' in self.headers:return self.send_error(404)
  self.send_response(204);self.end_headers()
  threading.Thread(target=self.server.shutdown).start()
 def do_GET(self):
  try:super().do_GET()
  except (BrokenPipeError,ConnectionResetError):pass
 def send_head(self):
  self.remaining=None
  path=self.translate_path(self.path)
  from pathlib import Path
  f=Path(path).resolve()
  if not f.is_relative_to(FINAL):return self.send_error(404)
  byte_range=re.fullmatch(r'bytes=(\d+)-(\d*)',self.headers.get('Range',''))
  if not byte_range or not f.is_file():return super().send_head()
  size=f.stat().st_size
  a,b=int(byte_range[1]),min(int(byte_range[2] or size-1),size-1)
  if b<a:return self.send_error(416)
  self.remaining=b-a+1
  self.send_response(206);self.send_header('Content-type',self.guess_type(path))
  self.send_header('Content-Length',str(self.remaining));self.send_header('Content-Range',f'bytes {a}-{b}/{size}');self.end_headers()
  file=f.open('rb');file.seek(a)
  return file
 def end_headers(self):
  self.send_header('Accept-Ranges','bytes')
  super().end_headers()
 def copyfile(self,source,dest):
  if self.remaining is None:return super().copyfile(source,dest)
  while self.remaining>0:
   part=source.read(min(131072,self.remaining))
   if not part:break
   dest.write(part);self.remaining-=len(part)
if __name__=='__main__':
 with http.server.ThreadingHTTPServer(('127.0.0.1',18765),Local) as server:
  print('http://127.0.0.1:18765/',flush=True)
  server.serve_forever()
